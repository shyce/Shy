-- Shy.HUD: on-screen boxes and the Edit Mode that arranges them (grid, snapping, arrow keys to nudge; a click
-- picks and opens the piece's panel, a drag moves, a click again in the same spot picks the next piece down; the
-- wheel does nothing here). Positions and scales are saved in ShyCoreDB.hud by id.
-- Its strip is LayoutBar.lua, what you did and take back Undo.lua, one piece sized as another Match.lua.
--
-- Carried in Edit Mode or by its header, any piece, ours or the game's, sticks to any other piece's side when dropped
-- against it, and goes where that one goes; a window only to windows (Sticks; saved as `dockTo`, `dock`, `along` like
-- every dock). In reach the seat shows and the host's side lights; let go, the seam lights and fades. Pulled off, it
-- is free. While its host is switched off it takes its place (Vacant). HUD.Stuck(box) says a stuck piece as numbers
-- and HUD.StickAt(box, offset) takes one typed. HUD.Refused(box, other) names the rule that keeps two apart.
-- Held a moment in reach of a seat, the piece is tried there: what would move for it glides to where the drop puts it,
-- and back as it leaves (Hand.Try, Glide.lua). A stack piece has a seat at each seam of a stack too, and keeps its
-- place there (saved.order). The seat it was taken from closes as it leaves. Escape puts it back.
--
-- A dragged box lines up with what is on the screen: other pieces as they look (a game frame's panel,
-- a deck's column), edge on edge or a seam apart, the screen's middle and a seam in from its edges.
-- Let go of within reach of its home it goes home: the place it was given is dropped (IsPlaced is false
-- again), so whoever arranges the screen has it back. An arranger therefore keeps a box's home up to
-- date while the player has it elsewhere too (SetHome moves nothing then).
--
--   local box = Shy.HUD.Create({
--       id = "xp", title = "XP stats",              -- its name in Edit Mode
--       width = 260, height = 90,
--       point = { "TOP", "TOP", 0, -140 },           -- default: box point, screen point, x, y
--       shown = function() return db.box end,
--       comes = true,                                -- optional: it shows and hides during play. What is docked
--                                                    -- to it keeps its place while it is hidden
--       away = function() return docked end,         -- optional: while true, another piece shows this box's
--                                                    -- content, so it is out of layout mode too
--       toggle = { label = "Stats", tip = "...",     -- optional: an on/off switch other addons can offer
--           get = function() return db.box end,      -- (ShyDock's deck shows a tab per box with one)
--           set = function(on) db.box = on end,
--           alert = function() return waiting end,   -- optional: wants attention
--           wanted = function() return run end,      -- optional: offer the switch only while true
--           caret = true,                             -- optional: the tab is a fold, as the menu's rows are: its name
--                                                    -- and a caret down while on, turned onward while off
--           menu = function(root) end,               -- optional, with caret: the box's header entries, which the
--                                                    -- deck's header offers while it stands for the box's
--           onText = "Just what's next",              -- optional: two or three words for what a click does
--           offText = "The whole guide" },            -- while on / off, when it isn't plain show / hide
--       switch = { get = function() return on end,  -- optional: it can be switched off. Its panel has an "On" box
--           set = function(on) end,                  -- (PiecePanel.lua). Off, it is not up in Edit Mode at all and
--           hint = "Hold Shift on a target." },      -- not counted in its group; found by name or picked it comes
--                                                    -- up grey, so it can be switched on.
--                                                    -- With `hint`, a few words on what it does and when. Whoever
--                                                    -- changes the setting behind it elsewhere (an options page)
--                                                    -- says so on the bus: "SHY_SWITCH" (id)
--       group = "trackers",                          -- what brings it up in Edit Mode. "screen": a piece you see
--                                                    -- as you play, always up there, as in a fight (a rule that
--                                                    -- fades it or keeps it for a fight is lifted: the piece asks
--                                                    -- HUD.Sampling(box)). Else the one of Show's groups it waits
--                                                    -- for (Show.ORDER, below). Here and on Adopt, where a game
--                                                    -- frame with none takes its Edit Mode system's (Frames.lua)
--       extent = frame,                              -- optional, here and on Adopt: the piece's whole window where
--                                                    -- that is more than the box (tabs over it, a head, a housing):
--                                                    -- a frame, or function(box) giving one (nil: the box). Edit
--                                                    -- Mode's line, fade and ground cover it, and a click on it
--                                                    -- picks the piece. On a piece of ours it is a frame of ours:
--                                                    -- it is raised with the piece while that is picked (Focus)
--       empty = function() return true end,          -- optional: true while it is up for play with nothing in it
--                                                    -- (a target's frame with no target). Edit Mode then shows
--                                                    -- its place only when asked for, by its name. A piece of
--                                                    -- the top's column says it in `top.empty`
--       grey = function() return words end,         -- optional: while it gives words, it shows grey in layout
--                                                    -- mode with them under its name (it stands in for something)
--       docked = function(box, on) end,             -- optional: taken into or out of a column of boxes;
--                                                    -- docked, a box hides its own panel art
--       fit = function(box, width, own) end,        -- optional: can be given another width (HUD.Fit); own:
--                                                    -- it is given none any longer, `width` the one it had
--       window = true,                               -- optional: a window: position saved and snapped, but
--                                                    -- not part of layout mode (no mover, no "Reset all")
--       dock = { to = box | id | function,           -- optional: it docks beside another window (a piece that
--                                                    -- isn't one: beside a `host`, the minimap's panel)
--                side = "LEFT", label = "Beside ..." },  -- (its host), a seam off, and moves with it. Docked
--                                                    -- on `side` until dragged away; dragged back near either
--                                                    -- side it docks there (an outline shows where). Docked, it
--                                                    -- takes the other side where its own runs off the screen,
--                                                    -- and lines its top up with the host's, or its foot where
--                                                    -- the tops would take it off the screen's foot. `label`
--                                                    -- names the switch in its menu (a function: asked each
--                                                    -- time, for a host that changes). `tall = true`, for a
--                                                    -- window that flows (`grip`): docked, it is as tall as
--                                                    -- its host on screen, however it is placed or sized, and
--                                                    -- only its width is the player's; free, it has the height
--                                                    -- of its own again (HUD.DockTall). `wide = true`, the
--                                                    -- same over or under it: as wide as its host on screen,
--                                                    -- only its height its own (HUD.DockWide; a function(box):
--                                                    -- asked each time, for a piece wide only at times). Such a
--                                                    -- piece is its host's skirt: the two land as one body, a
--                                                    -- push lands the host itself and turns the skirt to its
--                                                    -- other side, and a side you drop it on by hand is kept
--                                                    -- `back` names the pair from the host's end ("Over the
--                                                    -- debuffs"): shown as the host is brought to it to join
--       stack = true,                                -- optional: a piece that stacks. Docked to any host, it
--                                                    -- stands nearest that host. Other pieces docked on the
--                                                    -- same side stand past it, and are seated again when it
--                                                    -- shows, hides, docks, leaves or changes size. Several
--                                                    -- `stack` pieces stand in the order they docked.
--                                                    -- Over or under its host it is as wide as it; taken in
--                                                    -- hand it is its own width again. It docks only where
--                                                    -- bars stack: the screen's edges (HUD.ScreenEdge), a
--                                                    -- `host`, another `stack` piece, a piece made with
--                                                    -- `bars = true`, the game's map, chat and damage meter.
--                                                    -- Bus "SHY_HUD_STACK" (host)
--       bars = true,                                 -- optional: `stack` pieces dock over and under it
--       apart = true,                                -- optional: docked to action bars, it reads as a part of
--                                                    -- its own (a line between, or its own housing: Housings)
--       over = true,                                 -- optional: docked to action bars, it stands over their
--                                                    -- housing and never makes it bigger (the leave button)
--       housed = true,                               -- optional: it wears a housing as an action bar does (the
--                                                    -- experience bar): its own standing alone, and docked to
--                                                    -- bars, inside theirs or beside it (Housings)
--       host = true,                              -- optional: pieces with a `dock` dock beside it, and are
--                                                    -- dragged near it to dock (box.host = true on an adopted
--                                                    -- frame: measured by its housing, HUD.SetHousing)
--                                                    -- box.dockSlack = true: what docks under it hangs from rows
--                                                    -- the game keeps from us (the buffs'), so a piece docks under
--                                                    -- it let go of anywhere from its top to its foot
--       seat = false,                                -- optional, here and on Adopt: no piece docks to it, and one
--                                                    -- stuck to it before comes off. It docks to others as any
--                                                    -- piece does, and the one made for it (`dock.to`) hangs
--                                                    -- from it still. HUD.Refused says "nothing docks to it"
--       secure = true,                              -- optional: holds secure buttons (see below)
--       inCombat = true,                             -- optional, with secure: stay shown in combat
--       hang = true,                                 -- optional: keeps its top edge when resized (HUD.Resize),
--                                                    -- growing down while the screen has room under it, and
--                                                    -- up, standing on the screen's foot, while it hasn't.
--                                                    -- Let go of low on the screen, it keeps its foot instead
--                                                    -- and grows up (HUD.OpensUp)
--       grip = { flow = true, min = { 300, 200 } },  -- optional: how its corners and sides resize it (Grip.lua).
--                                                    -- Left out, they scale it; false, it has none
--       grab = true,                                 -- optional: a drag handle beside it (Grip.lua), for a piece
--                                                    -- that is small or covered by its own buttons
--       place = function(box) end,                   -- optional: its owner places it (anchored to what it keeps to);
--                                                    -- nothing saved places it. Its own numbers go in its entry
--                                                    -- (HUD.Entry), so layouts, undo and reset carry them
--       carry = function(box, dx, dy, done, px, py) end,   -- optional: it moves itself. A drag tells it how far
--                                                    -- the mouse went from the press (px, py), UIParent units, each
--                                                    -- frame, and once more let go (done true); an arrow key tells
--                                                    -- it one step (done "nudge"). Each lands as one undo step
--       claims = function() return false end,        -- optional: true while its owner takes the drop of it in
--                                                    -- hand (a bar joining another): no seat is shown or taken
--       free = true,                               -- optional: the screen's lock doesn't hold it (the window
--                                                    -- you set your screen up in). It never holds a window
--       top = { order = 30 },                        -- optional: it stands in the column down from the top's
--                                                    -- middle, which gives it its place (Top.lua). Asked
--                                                    -- back with Shy.HUD.TopOf(box): nothing is kept on the box
--       follow = function() return point end,       -- optional: a home that goes with what it stands by (the
--                                                    -- minimap's home: Shy.MinimapRect(true)). Looked at twice a second; nil
--                                                    -- keeps the last. A home another addon gives (SetHome)
--                                                    -- wins until SetHome(box, nil) hands it back
--       shows = true | { ... },                      -- optional: it wears a "when it shows" rule (Visible.lua;
--                                                    -- Shy.Settings.Shows gives its rows). A table: Visible.Piece's
--       name = "GlobalName",                         -- optional
--       addon = "ShyBuffs",                          -- optional: whose piece it is (box.addon), where another's file
--                                                    -- makes it; the addon whose file made it, unless told
--   })
--   box.ownSize = true                  -- the box offers its own sizes: no Size entries in its menu or panel
--   box.panel = function(panel, Put, group, width) end   -- adds the box's own controls to the editor's panel
--                                                        -- (PiecePanel.lua): build once, Put(widget, height) each time
--   Shy.HUD.Update(box)                 -- re-check `shown`
--   Shy.HUD.Switched(box)               -- its `switch` was turned: says so on the bus ("SHY_SWITCH"), and its look
--                                       -- in layout mode and its panel follow, as they do whoever says it
--   Shy.HUD.Resize(box, w, h)           -- new size; a `hang` box keeps its top edge (room allowing)
--   Shy.HUD.Folded(box, on)             -- folded away to its header (UI.PieceHead): no size to drag it to, so
--                                       -- its corner and sides offer none while it is (bus "SHY_HUD_FOLDED")
--   Shy.HUD.OpensUp(box)                -- a piece that folds (`hang`, or box.folds) opens upward: let go of low
--                                       -- on the screen it stands by its foot, or its home is a foot point
--   Shy.HUD.HasSize(box)                -- whether you sized this box by hand
--   Shy.HUD.SetUnlocked(true)           -- open layout mode; HUD.IsUnlocked()
--   Shy.HUD.Sample(box, fn)             -- a piece's sample, said after it was made (see Samples); HUD.Sampling(box),
--                                       -- HUD.Samples(); bus "SHY_HUD_SAMPLES", on
--   Shy.HUD.Extent(box)                 -- its whole window as Edit Mode's line runs round it, and how far off it the
--                                       -- line's middle stands: what stands on that line reads it (Grip.lua)
--   Shy.HUD.Picked()                    -- the piece picked in Edit Mode, and whether it may be moved and sized
--   Shy.HUD.DragHandle(box, titleBar)   -- a window's title bar drags it at any time
--   Shy.HUD.Carry(box, control)         -- a control on that bar: clicked as ever, but pressed and moved it
--                                       -- drags the window, and HUD.WasDragged(box) is true in its click
--                                       -- (UI.MenuButton does all of it with opts.drag = box)
--   Shy.HUD.CarryEdit(box, editBox, over)   -- an edit box on that bar: while nobody types in it, a click
--                                       -- puts the cursor in and a press that moves drags the window
--   Shy.HUD.Manage(box, frame, menu)    -- drag to move, right-click for the box's menu (size, align, lock,
--                                       -- reset) with menu(root)'s entries on top, in layout mode too;
--                                       -- box.more(root), set by whoever arranges it, adds entries after them;
--                                       -- box.menuOpts: UI.ContextMenu's opts for that menu ({ clear = true })
--   Shy.HUD.Menu(box, frame, menu)      -- what a piece with a header holds: right-click for the box's menu, as
--                                       -- Manage's, but a press never drags it (the header does)
--   Shy.HUD.RowMenu(box, row, menu)     -- opens the box's menu from a row inside the piece that was clicked: it
--                                       -- hangs from the row, held down while it is open (UI's opts.row)
--   Shy.HUD.ButtonMenu(box, button)     -- opens the box's whole menu from a button of the piece (a header's cog)
--   Shy.HUD.ScreenTools(root, before)   -- writes the two tools for the whole screen into a menu's foot: the lock
--                                       -- and Edit Mode. Every piece's menu has them, and the family's own menu
--   Shy.HUD.Manage(box, frame, false, when)   -- drag only, no menu (a frame with a right click of its own);
--                                       -- when: a function, the frame drags nothing while it is false
--   Shy.HUD.Grip(box, opts)             -- its corners and sides resize it (Grip.lua; a box of ours whose panel
--                                       -- wears brackets is held so without asking, and `grip` above says how)
--   Shy.HUD.Sized(frame)                -- an adopted game frame keeps a width and height of the player's
--   Shy.HUD.Lift(box, units, foot)      -- an adopted game frame stands that much shorter from its foot, its top
--                                       -- kept, for a moment (nothing saved; 0: as placed). `foot()` moves what is
--                                       -- drawn to its foot, before what is docked to it is placed again
--   Shy.HUD.Lifted(frame)               -- how far it stands lifted now, in UIParent units: add it back to dock to it
--   Shy.HUD.Cover(box, frame)           -- the box's mover lies over `frame` instead of the box (a deck's column)
--   Shy.HUD.SetOver(box, over)          -- how far that column stands over the box: its top stays put and on the screen
--   Shy.HUD.SetCarried(box, on)         -- another piece moves it (a box docked in a deck): no mover of its own,
--                                       -- nothing snaps to it; its own size and lock are kept
--   Shy.HUD.Lead(box, leader)           -- the box is part of `leader` (the top's column under its head): no mover,
--                                       -- handles, place, size or lock of its own, nothing snaps to it, and a
--                                       -- press that drags it drags the leader. nil frees it. HUD.Leader(box)
--   Shy.HUD.GoesWith(box, other)        -- while at home the box stands by `other` and follows it (Bookends' tall bar
--                                       -- by chat): `other` in hand can't dock to it or line up on it. nil or a new home
--                                       -- (SetHome) ends it
--   Shy.HUD.SetLocked(on)               -- the screen's lock: out of layout mode nothing is dragged or sized, title
--                                       -- bars and handles included; HUD.Locked(). Bus "SHY_HUD_LOCK" (on)
--   Shy.HUD.Release(box)                -- keeps the box where it stands, as a position the player set
--   Shy.HUD.StandAs(box, other)         -- a game frame stands as another did (place or dock, and what hung from
--                                       -- it); nothing is kept of the other's place
--   Shy.HUD.LetStand(box)               -- nothing is kept of where a game frame stands; it stays where it is
--   Shy.HUD.Dock(box, side)             -- a `dock` window docked on side ("LEFT", "RIGHT", true: the side it
--                                       -- had), or free where it stands (false). Shy.HUD.Docked(box): the side
--                                       -- it stands on now, nil while free
--   Shy.HUD.DockTo(box, host, side)     -- docks a piece to `host` on `side`, as dropping it there does. No host:
--                                       -- back to the host and side it was made for. Returns false and the rule's
--                                       -- name (HUD.Refused) when the two may not dock
--   Shy.HUD.HostOf(box)                 -- the piece it is docked to now, nil while free
--   Shy.HUD.Stacked(host, side)         -- the height the `stack` pieces docked on that side of `host` take, seams
--                                       -- included, UIParent units (0: none). Whoever places pieces of its own on
--                                       -- that side starts past it
--   Shy.HUD.ScreenEdge("top" | "foot")  -- the screen's top or bottom as a host (ids "screen.top", "screen.foot").
--                                       -- Only `stack` pieces dock to it, on the side that faces the screen
--                                       -- (host.edge), as wide as the screen less a seam each side. Dragged
--                                       -- within reach of the edge a `stack` piece docks there. HUD.Stacked(host,
--                                       -- host.edge) is the room the stack takes: whoever lays out the screen's
--                                       -- top or bottom starts past it, and hears "SHY_HUD_STACK" (host)
--                                       -- A `stack` piece hidden by its "when it shows" rule keeps its room.
--                                       -- Everything at its home placed from either edge (the game's map, buffs,
--                                       -- action bars and chat; a piece of ours at the point its addon made it
--                                       -- with) stands clear of that edge's stack, live as a bar is tried. One
--                                       -- placed from the screen's middle stays
--   Shy.HUD.EdgeLaid(fn)                -- fn(edge) is the room a layout wrote into the game's own places for the
--                                       -- stack on "top" or "foot" (ShyDock's console): those frames add the rest
--   Shy.HUD.Settled()                   -- a whole screen was laid in this call: bars' news and housings now,
--                                       -- then SHY_SETTLED, so nothing follows it a frame late
--   Shy.HUD.Turning()                   -- whether the bars hanging over or under the piece in hand turn to its
--                                       -- other side now (pushed home on a host or the screen's edge): they
--                                       -- glide there (Glide.lua)
--   Shy.HUD.Against(box)              -- what it stands against (in hand: where it would land): the side of it
--                                       -- facing its host and the edge it lines up with there, else the side
--                                       -- touching another piece or the screen's edge. Bus "SHY_HUD_AGAINST"
--   Shy.HUD.DockTall(box)               -- the height a `dock` window takes from its host now (`tall`), in its
--                                       -- own units; nil while it has its own (free, or never matched)
--   Shy.HUD.TallHost(box)               -- the window it stands beside so, as tall as it; nil while it doesn't
--   Shy.HUD.DockWide(box)               -- the width a `dock` piece takes from its host now (`wide`), in its own
--                                       -- units; nil while it has its own (free, beside its host, or never matched)
--   Shy.HUD.DockRoom(box, tall, own)    -- how wide a window docked beside its host may be before it meets another
--                                       -- piece or the screen's edge, UIParent units; nil while it isn't beside it
--   Shy.HUD.SetHousing(frame, region)   -- the panel an addon draws for a game frame, larger than the frame
--                                       -- itself (ShyChat's window, ShySkin's minimap): the editor's sheet
--                                       -- fits it. nil takes it back. Shy.HUD.HousingOf(frame)
--   Shy.HUD.SetBlock(region, frames, title) -- several game frames in one panel (the action bars' housing): other
--                                       -- pieces dock to the panel's edges and line up with them, not each frame's.
--                                       -- frames[1] speaks for it. No frames takes it back. Shy.HUD.BlockOf(frame)
--   Shy.HUD.KeepOnScreen(frame, region) -- only `region` of a game frame must stay on the screen (the minimap's
--                                       -- header): what hangs from it turns away from the edge by itself, so
--                                       -- the frame may be dragged as far as that region goes. nil: all of it
--   Shy.HUD.Turns(box, region, tall)    -- what hangs under `region` (its header) turns over it where the screen
--                                       -- has no room under it: tall() is how far it hangs, UIParent units. Only
--                                       -- the region stays on the screen. Measured live as the piece is dragged:
--                                       -- bus "SHY_HUD_TURNED" (box, up) the moment it turns. HUD.TurnedUp(box)
--   Shy.HUD.WasDragged(box)             -- in a click handler: did this press end a drag
--   Shy.HUD.IsHeld(box)                 -- locked where it is now: a press won't move it
--   Shy.HUD.Holding()                   -- the screen's lock holds its pieces now: locked, and Edit Mode isn't open.
--                                       -- The one question for anything else the lock holds (a chat's shell).
--                                       -- Not about a fight: what a fight guards is asked of its own
--   Shy.HUD.DRAG_START                  -- how far a press travels before it drags, pixels (UI.MOTION.pull)
--   Shy.HUD.Hand(who, on)               -- something that is no piece is carried by the mouse (a chat tab), or let go
--   Shy.HUD.InHand()                    -- a piece is being dragged, or sized by a handle: the mouse is its
--   Shy.HUD.OverWindow()                -- the mouse is on a window (ours, or a game window held by its corners)
--   Shy.HUD.WindowOn(left, bottom, right, top)   -- a window lies over some of that rectangle (UIParent units):
--                                       -- what stands over the game's frames gives way there (Drawer.lua)
--   Shy.HUD.AnyWindow()                 -- one of our windows is open: on the screen, not just shown by its own
--                                       -- flag (one hung from a game window goes with it)
--
--   local box = Shy.HUD.Adopt(DamageMeter, {        -- a Blizzard frame as a box
--       id = "shyskin.meter", title = "Damage meter",
--       active = function() return db.move end,     -- optional: while false, Blizzard places the frame
--       editMode = true,                             -- an Edit Mode frame: moving it there releases it
--       taken = function(box) end,                   -- optional, with editMode: it was moved in Edit Mode
--       reset = function(box) end,                   -- optional, with editMode: Edit Mode's "Reset To Default
--                                                    -- Position" was pressed (after Blizzard placed it)
--       plain = true,                                -- optional: anchor with SetPointBase (see Anchor)
--       scale = true,                                -- optional: layout mode may resize it
--       mover = false,                               -- optional: no mover in Edit Mode. Its owner moves it, and
--                                                    -- nothing docks to it unless `host` is set
--       host = true,                                 -- optional: pieces dock to it, as on Create
--       ghost = true,                                -- optional: its place can be shown while the game hides the
--                                                    -- frame (a cast bar), over any piece it stands within, once
--                                                    -- its group is on or it was looked for. A function(box) is
--                                                    -- asked each time
--       sample = function(on, box) end,              -- optional, here and on Create: show or put away a sample
--                                                    -- of the piece while the screen is arranged (Samples)
--   })
--   Shy.HUD.Apply(box)                  -- after `active` changes
--   Shy.HUD.Adopted(frame)              -- the box a Blizzard frame was adopted as, or nil
--
-- An adopted frame keeps Blizzard's visibility, and its size unless `scale`. Nothing is written onto it:
-- the box is a proxy table that forwards calls. When Blizzard re-anchors the frame it is moved back to
-- the saved position, or to its home (HUD.SetHome); reset returns it to the home or to Blizzard's last
-- anchors. ShyCore adopts every Edit Mode frame (Frames.lua); an addon that adopts one of them later
-- takes it over, and the frame is first handed back to Blizzard's place and size.
--
-- Edit Mode is the layout editor, dressed in Shy's look by ShySkin: while it is open, movers stand on
-- Shy's own boxes (Edit Mode moves its frames itself), a veil lies over the world and IsUnlocked() is true.
--   Shy.HUD.LayoutButton(parent, width)   -- an "Edit Mode" button: opens Edit Mode (secure, see Key)
--   Shy.HUD.EditModeKey(button)           -- the same on a button of your own
--   Shy.HUD.Overlay(frame, opts)          -- the look of a piece being arranged (movers, Edit Mode's highlights)
--   Shy.HUD.Act                           -- what a picked piece can be asked to do (PiecePanel.lua)
--   Shy.HUD.Veil()                        -- how strong the veil lies now (0.5); nil while it is away
--   Shy.HUD.WantPanel(on)                 -- the picked piece's panel asked for, or closed. One owner: every right
--                                         -- click, double click and Settings goes through it. Bus "SHY_HUD_PANEL"
--                                         -- (on, box). Shy.HUD.PanelWanted() -> the piece whose panel is up, or nil
--   Shy.HUD.OnOpen(box), Shy.HUD.OnShut()  -- set by the panel (PiecePanel.lua): the core says when it opens and shuts
--   Shy.HUD.Tab()                         -- the picked piece's name tab as it stands (where: "above", "inside",
--                                         -- "below"; its Settings button's rect). It keeps clear of the handles'
--                                         -- reach: Shy.HUD.GripReach() -> a side's and a corner's, screen pixels
--   Shy.HUD.DragTurn(box)                 -- in hand, a piece that hangs over or under its header turns as the
--                                         -- screen's room says, and what rides on it is read again the next step
--
-- For an addon that arranges the whole screen:
--   Shy.HUD.Each(fn)   Shy.HUD.Find(id)   Shy.HUD.IsPlaced(box)   Shy.HUD.IsChanged(box)   Shy.HUD.SetHome(box, point, scale)
--   Shy.HUD.InLayout(box, comes)        -- part of the layout, visible or not: what placement code asks
--   Shy.HUD.HomeShift(box, game)        -- dx, dy from where the box stands to its home, in UIParent units (0, 0 at home);
--                                       -- game: to the game's own anchors, whoever seated it (nil: can't be told)
--   Shy.HUD.SetHome(box, point, scale, { w, h })   -- an adopted game frame (HUD.Sized) at that size too, in its own
--                                       -- units, until the player sizes it: nil gives it back its own
--   Shy.HUD.Corner(window, w, h) -> l, b, r, t   -- a window's own spot at the bottom right, clear of every piece
--   Shy.HUD.Clear(l, b, r, t, except)            -- true if a rect overlaps no visible piece (ignoring `except`)
--   Shy.HUD.Forget(box)   Shy.HUD.Fit(box, width)   Shy.HUD.SetDocked(box, on)   Shy.HUD.SetStill(box, on)
--   Shy.HUD.ForgetSize(box)              -- a size you gave it let go of, its place kept; true when it had one
--   Shy.HUD.LinkTopLeft(flag, ids, heights)      -- conversational views that share one top-left slot, synced both ways
--   Shy.HUD.SetDocked(box, true, hold)   -- held in a deck that moves itself as one of its handles sizes it:
--                                       -- hold(box, dx, dy, done), the UIParent units the side the handle doesn't
--                                       -- move has drifted (the deck seats it by its foot); done once let go
--   Shy.HUD.SetScale(box, scale)   -- a window's own Scale setting: kept as its scale, and drawn so now
--   Shy.HUD.Attach(box, to, point, relativePoint, x, y)   Shy.HUD.IsDragging(box)
--   local to, x, y = Shy.HUD.HangFrom(box, to, relativePoint, x, y)   -- the frame to hang `box` from where `to` is a
--                                       -- texture, and how far off it: the game hangs no guarded frame from a texture
--
--   Shy.HUD.GridStep(v)          -- a distance rounded to the grid (unchanged with Shift held)
--   local x, y = Shy.HUD.Guide(frame)   -- a game window an addon drags itself: on every frame of the drag
--                                -- and as it is let go of, the guides show what it lines up with, and
--                                -- x, y put its BOTTOMLEFT on the screen's there (its own units), or nil
--   Shy.HUD.Unguide()            -- that drag is over: the guides go
--   Shy.HUD.ResetAll()
--   Shy.HUD.Toggle()             -- layout mode opened or closed, as its key does (HUD.TOGGLE: the binding)
--   Shy.HUD.Light(box, words)    -- a piece lit with a few words on it; nil: none
--   Shy.HUD.OpenAt(box, words)   -- layout mode opened on a piece (a box or its id): picked, and lit for a moment so
--                                -- the eye finds it. Returns whether the mode is open, and the piece picked
--   Shy.HUD.OpenFor(addon, id)   -- the same on an addon's piece ("ShyBuffs"): the one with that id, else its first
--                                -- on the screen; none: the mode alone. box.addon is whose file made the piece
--                                -- (`addon` in its definition says otherwise)
-- A tool of layout mode joins in by wrapping one of these (each calls the one before it):
--   Shy.HUD.KeyDown(key) -> true      the key is its own, while the movers are out
--   Shy.HUD.OnPress(box) -> true      a left press on a mover is its own (the piece to match)
--   Shy.HUD.OnLook(box)               a mover's look changed (the mouse came or went, it was picked)
--   Shy.HUD.Sifted(box) -> true       the box's mover is put away for now (a piece looked for by name)
--
-- Secure boxes: frames holding secure buttons can't be shown, hidden, moved or resized in combat. A
-- `secure` box hides in combat through a state driver, and changes requested in combat are applied
-- after it. Resize one only when not InCombatLockdown().
--
-- Bus: "SHY_HUD_LAYOUT" (on) as layout mode opens and closes, once everything is up or put away; "SHY_HUD_CLOSING"
-- as it starts to close, before anything is put away (IsUnlocked() is false already): what a piece keeps in its
-- box for the mode comes out here; "SHY_HUD_PICKED" (box, was) as the picked piece changes;
-- "SHY_HUD_MOVING" / "SHY_HUD_MOVED" (box)
-- as a drag or resize starts and ends (MOVED otherwise only once the box stands otherwise: Act.Moved); "SHY_HUD_PLACES" once every piece's place and size were put back (HUD.PutPlaces); "SHY_HUD_SIZING" (box) after each step of a handle's drag, once the box is
-- held where the step leaves it; "SHY_HUD_RESIZED" (box) from HUD.Resize, when the size changed;
-- "SHY_HUD_RESET" (box, what) after its place, size or both ("place", "size", nil) were reset from its panel or menu;
-- "SHY_HUD_DRAGGING" (box) each frame a box in hand has moved: what stands by it follows it as it goes;
-- "SHY_SETTLED" from HUD.Settled, once a whole screen was laid in one call: measure now, not next frame;
-- "SHY_HUD_CARRIED" (box, host) as a box docked to one in hand (or to what is) is seated again on the way, each frame
-- the host moves: what lays itself out by where it stands does it then, not only once the host is let go of;
-- "SHY_HUD_STILL" (box) when a box becomes still (built into another piece) or free again: what draws its place in
-- Edit Mode (ShySkin) shows or hides it.
-- "SHY_HUD_AGAINST" (box, side, level) as what a piece in hand would stand against changes (HUD.Against);
-- "SHY_HUD_PREVIEW" (box, host, was) as a piece in hand is tried in a seat on `host` (nil: in none now; was: the host it
-- was tried on before, or nil), and as it is taken up from a seat on `was`. Said inside a glide (HUD.Glide): whatever
-- is arranged round it then glides with it;
-- "SHY_HUD_SCALED" (box) whenever a box's scale is set (what is drawn in whole screen pixels fits again);
-- "SHY_HUD_COVERED" (on) as the world map takes the whole screen and gives it back (HUD.IsCovered()).

local Shy = Shy
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme
local core = Shy.core
local HUD = {}
Shy.HUD = HUD

local boxes = {}
-- The windows: ours, and the game's held by their corners (HUD.Window). seen: those on screen as last looked up,
-- at: when, stale: one came or went since, KEEP: seconds they are kept at most.
local windows = { seen = {}, at = 0, stale = true, KEEP = 0.5 }
local owners = {}          -- Blizzard frame -> the box it was adopted as
local unlocked = false
local alongside = false    -- unlocked because Edit Mode is open
local covered = false      -- the world map has the whole screen: no box shows (see Covered)
local selected             -- the box arrow keys nudge
local waiting = {}         -- secure boxes with changes to apply after combat
local Follow               -- places again what is docked to a box (Docking, below)
local Rect                 -- a box's rectangle in UIParent units (Dragging with snapping, below)
local Face                 -- the edges a box stands by on the screen (Dragging with snapping, below)
local MoverShown           -- whether a box's mover shows (Boxes, below)
local Look                 -- a mover's look, by what its box is doing (below)
local dragging             -- the box in hand (Dragging with snapping, below)
local keeps = false        -- the box in hand keeps to the mouse: it lines up only as it is let go (HUD.TakeUp); a
                           -- function: it lines up while that says so
local Show = {}            -- what Edit Mode brings up that play isn't drawing (Show, below)
local Samples = { list = {}, by = {}, on = false, up = 0 }   -- the pieces' samples (Samples, below)
local Measure = {}         -- the picked piece measured against the screen (Measuring, below)
local GRID = 16
-- How a carry feels: every number of it, in UIParent units (speeds in units a second).
--   snap        this near a line (the screen's, another piece's edge, the grid's), a dragged edge lands on it
--   seam        the gap two pieces keep: a dragged box snaps this far off another's side
--   seat        a box let go of this near its home goes home
--   rejoin      a piece this near a seat docks there: any seat, its made one too, from either end of the pair
--   stay        the line or seat a piece stands on now is this much nearer than it measures: no flicker between two
--   push        a piece pushed past where its skirt lands lands itself at least this far on (Hand.Need)
--   keep        this much of a piece carried off the screen with Shift stays on it, to take it by again
-- The reach grows with the hand's speed: a quick or long move is caught from far, a slow fine one only a unit or two
-- off. slow, fast: the speeds at the two ends; snapSlow and rejoinSlow the reach at the slow end (snap and rejoin at
-- the fast one). smooth: the newest sample's share of the speed, each step. hold: a seat a piece stands in keeps it
-- this far at least, however slow the hand (the detent: felt, never fighting a clear pull).
-- Rails: a piece on a seat or a line, moved mostly along one axis (rail times as far along as across), keeps the
-- other; it breaks away once the hand goes breakSlow across (breakFast at speed).
--   border      a strong line reaches this share of a seat's reach: a twin's (Hand.Like), or a border a sized edge meets
--   twinPull    a twin's line counts as this much of its distance against a seat's other places
-- A window brought beside another docks by a fixed zone, not by the hand's speed (Snap):
--   windowIn    this near the side (past the seam) it takes the seat, where the hand has it along the side
--   windowOut   in the seat, it is kept till pulled this far off (and STAY): more to leave than to take
--   align       along the side, within this of the host's near edge, middle or far edge it is made level with it
--   near        a near twin: the smaller is at least this share of the larger, both ways (your frame and your target's)
local FEEL = { snap = 5, seam = 4, seat = 12, rejoin = 36, stay = 2, push = 8, keep = 16,
	slow = 90, fast = 900, smooth = 0.4, snapSlow = 1, rejoinSlow = 6, hold = 12, windowIn = 12, windowOut = 16, align = 10,
	rail = 2.5, breakSlow = 6, breakFast = 22, border = 0.6, twinPull = 0.5, near = 0.75 }
HUD.FEEL = FEEL
local SNAP = FEEL.snap
local SEAM = FEEL.seam
HUD.SEAM = SEAM            -- (every piece of ours keeps it from its neighbour)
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

-- The piece a box is part of (HUD.Lead), else the box itself: what a press on it drags.
local function Lead(box)
	local n = 0
	while box.leader and n < 8 do box, n = box.leader, n + 1 end
	return box
end

-- Drops a box's entry once nothing in it differs from where and how the box starts.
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

-- Off its host, to stand by itself: a piece made to dock keeps that it stands free (`dock = false`); one you stuck
-- to another forgets it. Either way the one it stood beside is forgotten: kept, it would count as hanging from that
-- one still, and that one could never dock to it (the bags pulled off the loot record).
local function Loosen(box)
	local saved = Keep(box)
	saved.snug = nil
	if box.dock then
		saved.dock, saved.dockTo, saved.along = false, nil, nil
	else
		saved.dock, saved.dockTo, saved.along = nil, nil, nil
	end
end

-- Something of a piece's changed that you can take back (Undo.lua): what, in a word, and whether it carries on from
-- the last (a key held down). box nil: any piece may have.
local function Changed(box, what, run)
	if HUD.Undo then HUD.Undo.Note(box, what, run) end
end

-- Box units per UIParent unit. An adopted frame can have a scaled parent (the objective tracker),
-- and anchor offsets are in its effective scale.
-- (carry.ui: the screen's scale while a piece is in hand, read once a carry: Hand.Scale.)
local carry = {}
local function Scaled(box)
	return box:GetEffectiveScale() / (carry.ui or UIParent:GetEffectiveScale())
end

-- What the game guards can't be moved, shown or hidden in a fight: a secure piece of ours, a game frame that is
-- protected, and one of ours the game guards for what it holds (a window with a secure ×, the shops' and the flight
-- master's: a frame with a protected frame in it, or one a protected frame is anchored to, is protected too).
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

-- On screen, as far as can be told: an adopted frame's visibility can be secret.
local function Visible(frame)
	local shown = frame:IsVisible()
	return not issecretvalue(shown) and shown == true
end

-- An Edit Mode frame's SetPoint is EditModeSystemMixin:SetPointOverride, which also notifies Edit
-- Mode's manager; the engine's own is kept as SetPointBase (SetScaleBase for SetScale). A `plain` box
-- uses the Base ones so no Edit Mode code runs tainted: required for protected frames (action bars).
local function Clear(box)
	if box.plain and box.ClearAllPointsBase then box:ClearAllPointsBase() else box:ClearAllPoints() end
end
-- The game hangs no frame it guards from a region that is no frame (a texture: a housing's outline), nor from a frame
-- that hangs from one. So a piece hangs from frames alone. What to hang `box` from in place of `to`, and how far off
-- its `rel` point, the box's units: `to`, x and y themselves where it is a frame.
--   an outline hung by its two corners from one frame: that frame, by as far as the outline is set in from it. The
--   game then moves the box as the frame moves or is sized, as it would by the outline
--   any other region: the frame it is drawn on, by how far apart the two stand now
function HUD.HangFrom(box, to, rel, x, y)
	x, y = x or 0, y or 0
	if to == UIParent or type(to) ~= "table" or not to.IsObjectType or to:IsObjectType("Frame") then return to, x, y end
	rel = rel or "CENTER"
	-- (Where `rel` is along a side: 0 its left or foot, 1 its right or top.)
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

-- Blizzard frames that keep a width and height of the player's (HUD.Sized) -> the size Blizzard last
-- gave them.
local sized = setmetatable({}, { __mode = "k" })

-- A saved width and height (the box's entry, as w and h), else Blizzard's own again; less a lift
-- (HUD.Lift), else as it was before the lift.
local function ApplySize(box, saved, active)
	local own = sized[box.foreign]
	local lift = box.lift or 0
	if not own and lift == 0 and not box.lifted then return end
	local w, h
	if own and active and saved and saved.w and saved.h then
		w, h = saved.w, saved.h
		box.resized = true
	elseif own and active and box.givenSize then
		-- (The size its home gives it, while you haven't sized it yourself.)
		w, h = box.givenSize[1], box.givenSize[2]
		box.resized = true
	elseif box.resized or lift > 0 or box.lifted then
		box.resized = nil
		local base = own or box.unlifted
		if base then w, h = base.w, base.h end
	end
	-- (A height its owner gives it, HUD.Tall: over the one it keeps, whichever that is. Taken away, that one is back.)
	if own and active and box.tallAs then
		w, h = w or own.w, box.tallAs
		box.resized = true
	end
	if not (w and h) then return end
	box.applying = true
	box:SetSize(w, h - lift)
	box.applying = false
end

-- How much of a lift an anchor at `point` rises by: all of it at the foot, half at the middle, none at
-- the top, so the top stays where it was.
local function Rise(point)
	if type(point) ~= "string" or point:find("TOP") then return 0 end
	return point:find("BOTTOM") and 1 or 0.5
end

-- Whether a box already hangs by that one point of UIParent: it is applied again and again (Blizzard's
-- layout passes set an adopted frame's scale and points over and over, and each comes back here), and
-- moving it to where it is would run every hook on its SetPoint for nothing.
local function Stands(box, point, relativePoint, x, y)
	if box:GetNumPoints() ~= 1 then return false end
	local p, to, rp, px, py = box:GetPoint(1)
	if issecretvalue(px) or issecretvalue(py) or issecretvalue(p) or issecretvalue(rp) then return false end
	return p == point and to == UIParent and rp == relativePoint and type(px) == "number" and type(py) == "number"
		and math.abs(px - x) < 0.01 and math.abs(py - y) < 0.01
end

-- A placed piece holds the edge of the screen it stands nearest: a side, a corner or the middle. Its entry says which
-- (ax across and ay up: 0, 0.5 or 1) and how far its own corner stands from it (dx, dy, in its own units). So it
-- keeps its distance at any resolution and UI scale. By the right edge it holds by its right side and by the top by
-- its top, so it grows away from them; anywhere else by its left and its foot, as it always grew. x, y and top stay
-- beside them: its left, foot and top as it was kept. An entry without ax is from before: it is read by x and y,
-- and given its edge where it stands, once its piece is on screen (Edge.Sweep).
-- (A window holds by its left and its foot wherever it stands: its left edge stays as it changes width, and Across
-- keeps it on the screen. A piece that hangs holds by its top or its foot, whichever edge is near.)
-- (FAR: no typed offset puts a piece further than this from where it hangs.)
local Edge = { ACROSS = { [0] = "LEFT", [0.5] = "", [1] = "RIGHT" }, UP = { [0] = "BOTTOM", [0.5] = "", [1] = "TOP" }, WAIT = 0.5, FAR = 4000 }

function Edge.Third(middle, whole)
	return middle < whole / 3 and 0 or middle > 2 * whole / 3 and 1 or 0.5
end

function Edge.Point(ax, ay)
	local point = Edge.UP[ay] .. Edge.ACROSS[ax]
	return point == "" and "CENTER" or point
end

-- The corner of its own a piece holds by: 0 or 1 across, and up.
function Edge.Own(box, saved)
	local across = saved.ax == 1 and not box.window and 1 or 0
	if box.hang then return across, saved.top and 1 or 0 end
	if box.window then return across, 0 end
	return across, saved.ay == 1 and 1 or 0
end

function Edge.Drop(saved)
	saved.ax, saved.ay, saved.dx, saved.dy, saved.over = nil, nil, nil, nil, nil
end

-- A piece that is the foot of a taller column (HUD.SetOver: box.over, how far the column stands over it). Its entry
-- keeps how tall the column was as it was placed (saved.over): grown since, the foot stands that much lower, so the
-- column's top stays where you put it.
function Edge.Grown(box, saved)
	return box.over and saved.over and box.over - saved.over or 0
end

-- `y` kept so that the column is on the screen: its foot first, then its top, which always wins.
function Edge.Under(box, saved, point, relativePoint, y)
	if not box.over or saved.off then return y end
	local s, tall, height = Scaled(box), UIParent:GetHeight(), box:GetHeight()
	local level = relativePoint:sub(1, 3) == "TOP" and tall or relativePoint:sub(1, 6) == "BOTTOM" and 0 or tall / 2
	local foot = level / s + y - (point:sub(1, 3) == "TOP" and height or 0)
	local kept = math.min(math.max(foot, 0), tall / s - height - box.over)
	return y + kept - foot
end

-- The edge an entry's x, y and top stand nearest, for the size its piece has now.
function Edge.Keep(box, saved)
	local s = Scaled(box)
	local w, h = box:GetWidth(), box:GetHeight()
	if not (saved.x and saved.y) or issecretvalue(w) or issecretvalue(h) or issecretvalue(s) or s <= 0 then return Edge.Drop(saved) end
	local wide, tall = UIParent:GetWidth() / s, UIParent:GetHeight() / s
	local bottom = saved.top and box.hang and saved.top - h or saved.y
	saved.over = saved.over or box.over
	saved.ax, saved.ay = Edge.Third(saved.x + w / 2, wide), Edge.Third(bottom + (h + (saved.over or 0)) / 2, tall)
	local across, up = Edge.Own(box, saved)
	saved.dx = saved.x + across * w - saved.ax * wide
	saved.dy = bottom + up * h - saved.ay * tall
end

-- The anchor an entry asks for: its own point, the screen's, and the offsets.
function Edge.Held(box, saved)
	local point, to = Edge.Point(Edge.Own(box, saved)), Edge.Point(saved.ax, saved.ay)
	return point, to, saved.dx, Edge.Under(box, saved, point, to, saved.dy - Edge.Grown(box, saved))
end

-- Onto its edge where it stands, and nothing else: no size, scale or dock is looked at (HUD.Apply does those).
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

-- As a layout goes on, the game measures its own pieces: its side bars get the room between the minimap and the menu.
-- A map we hold low leaves them none, and they are never placed. So while the game lays them, its pieces stay where it
-- puts them. They go to their places with us once it is done.
Edge.late = {}   -- the pieces that wait, in order, and each as a key
function Edge.Aside(box)
	if EditModeManagerFrame.layoutApplyInProgress ~= true or Edge.late[box] then return end
	Edge.late[box] = true
	Edge.late[#Edge.late + 1] = box
	-- (The game's code failed on the way: a frame on, they go anyway.)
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

-- x, y and top as the piece stands now: what reads them reads the truth after the screen changed.
function Edge.Mirror(box, saved)
	local left, bottom = box:GetLeft(), box:GetBottom()
	if not left or issecretvalue(left) or issecretvalue(bottom) then return end
	saved.x, saved.y = left, bottom + Edge.Grown(box, saved)
	if saved.top then saved.top = box:GetTop() end
end

-- Entries from before get their edge: each piece on screen with a size of its own, where it stands. Never while you
-- arrange (what you did not touch is not a change), and never in a fight for what a fight guards.
-- (After the screen changed size, each piece is placed again for the room it has now, and x, y and top read true.)
function Edge.Sweep()
	Edge.armed = nil
	if unlocked then return end
	-- (Never while something is in your hand: what you carry keeps to the mouse. Looked at again a moment later,
	-- and as a piece is let go.)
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

-- The screen's top and bottom as hosts. Each is a frame one unit tall just off the screen, a seam in from the left
-- and the right. A `stack` piece docks to one like to any host: only on the side that faces the screen (host.edge),
-- a seam in from the edge, as wide as the host. They are no pieces: no list holds them and Edit Mode never shows them.
-- HUD.Find gives them by id, HUD.ScreenEdge by name.
Edge.hosts, Edge.NAMES = {}, { "top", "foot" }
function Edge.Host(name, id, edge, title, words)
	local host = CreateFrame("Frame", nil, UIParent)
	host.id, host.edge, host.title, host.says, host.host = id, edge, title, words, true
	host:SetSize(1, 1)
	host:SetPoint(edge == "BOTTOM" and "BOTTOM" or "TOP", UIParent, edge == "BOTTOM" and "TOP" or "BOTTOM", 0, 0)
	Edge.hosts[name], Edge.hosts[id] = host, host
end
Edge.Host("top", "screen.top", "BOTTOM", "Top of the screen", "top of the screen")
Edge.Host("foot", "screen.foot", "TOP", "Bottom of the screen", "bottom of the screen")
-- Sizes both hosts to the screen. What is docked to one is placed again when its width changed.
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

-- Saved position first, then a given home, else Blizzard's own anchors; and a saved scale, else the
-- home's scale (SetHome's `scale`, on Blizzard's), else Blizzard's.
-- The scale a game anchor was set at. The game divides its offsets by the frame's scale as it stands, ours too
-- (a row shrunk in its drawer), so each anchor keeps the scale it came with.
local function SetAt(box, point)
	return point.scale or box.homeScale or 1
end

-- The room an edge's stack takes, less what a layout already wrote into the game's own places for it
-- (HUD.EdgeLaid). UIParent units, never below 0.
function Edge.Room(name)
	local done = Edge.laid and Edge.laid(name) or 0
	return math.max(0, HUD.Stacked(Edge.hosts[name], name == "top" and "BOTTOM" or "TOP") - done)
end

-- A game frame at its home on the screen's top or bottom (the map, the buffs and the objectives hung from the top;
-- the action bars, your frames and chat stood on the foot) stands clear of the bars stacked on that edge, as our
-- pieces do. Everything the game placed from that edge moves by the whole stack together, as a console of ours
-- stands higher on the foot's: what hangs under the map stays under it, the bars stay on each other. One placed
-- from the screen's middle stays. How far down, UIParent units: negative is up (the foot's stack), 0 for none.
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

-- The game frames at home by the screen's edges placed again: a stack there changed, or what a layout laid for it.
-- One of our pieces at the home its own addon made it with (no layout gave it another, it follows nothing) on the
-- screen's top or foot stands clear of that edge's stack, as the game's frames do (Edge.Sink). It moves by the whole
-- stack: no layout wrote it round the bars. How far down, UIParent units: negative is up, 0 for none. Windows stay.
function Edge.Made(box)
	local p, made = box.defaultPoint, box.madePoint
	if box.window or box.followFn or type(p) ~= "table" or type(made) ~= "table" then return 0 end
	if p ~= made and not (p[1] == made[1] and p[2] == made[2] and p[3] == made[3] and p[4] == made[4]) then return 0 end
	local relative = p[2]
	if type(relative) ~= "string" then return 0 end
	if relative:sub(1, 3) == "TOP" then return HUD.Stacked(Edge.hosts.top, "BOTTOM") end
	if relative:sub(1, 6) == "BOTTOM" then return -HUD.Stacked(Edge.hosts.foot, "TOP") end
	return 0
end

function Edge.Resink()
	for _, box in ipairs(boxes) do
		if box.foreign then
			if box.sunk or Edge.Sink(box) ~= 0 then HUD.Apply(box) end
		elseif box.edged or Edge.Made(box) ~= 0 then
			HUD.Apply(box)
		end
	end
end

-- The game's two stacks: the one over its bottom bars (the cast bar, the extra ability) and the one beside its side
-- bars (the objectives). The game measures only bars that are visible. A bar of ours standing in for a game bar it put
-- away (in a hidden frame) isn't measured, so the stack drops onto ours. A frame hung in a stack moves by what the game
-- would have left for its bar: up, or left. Only a bar of ours over the game bar of its number counts.
-- gap: the right stack's gap to the side bars, as the game leaves it (EditModeUtil:GetRightContainerAnchor).
local Stacks = { BARS = { bar1 = "bottom", bar2 = "bottom", bar3 = "bottom", bar4 = "right", bar5 = "right" },
	FRAMES = { bottom = "BottomManagedFrameContainer", right = "RightManagedFrameContainer" }, gap = 5, rise = 0, aside = 0 }

-- A frame's rect in UIParent units: left, bottom, right, top. nil when it can't be read.
function Stacks.Rect(frame)
	local l, b, r, t = frame:GetLeft(), frame:GetBottom(), frame:GetRight(), frame:GetTop()
	if not (l and b and r and t) or issecretvalue(l) or issecretvalue(b) or issecretvalue(r) or issecretvalue(t) then return nil end
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return { l * k, b * k, r * k, t * k }
end

-- An anchor of a game frame in full: point, frame, its point, x, y. SetPoint may leave out the frame (then it is the
-- parent) and its point (then it is the same point). The stacks lay their frames out the short way: point, x, y.
function Stacks.Full(box, at)
	local point, to, rel, x, y = at[1], at[2], at[3], at[4], at[5]
	local parent = box.foreign and box.foreign:GetParent()
	if type(to) == "number" then return point, parent, point, to, rel end
	if type(to) == "string" then to = rawget(_G, to) end
	if to == nil then to = parent end
	if type(rel) == "number" then return point, to, point, rel, x end
	return point, to, rel or point, x or 0, y or 0
end

-- Which stack an anchor's frame is: "bottom", "right", or nil.
function Stacks.Of(to)
	if type(to) ~= "table" then return nil end
	for side, name in pairs(Stacks.FRAMES) do
		local stack = rawget(_G, name)
		if stack and (to == stack or to == stack.BottomManagedLayoutContainer) then return side end
	end
	return nil
end

-- How far each stack moves: the bottom one up, the right one left (UIParent units). Measured once a frame.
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

-- How far a game frame hung in a stack moves: across (negative is left) and up, UIParent units. 0, 0 for any other.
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

-- The frames hung in a stack placed again: our bars or the game's came or went, or the game moved a stack.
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

-- fn(edge) is how far the game's own places already stand off the bars on that edge ("top" or "foot": a layout
-- written round them), UIParent units. Game frames at home there move by only the rest (Edge.Sink). Told again when
-- that changes.
function HUD.EdgeLaid(fn)
	Edge.laid = fn
	Edge.Resink()
end

-- (docked: its size and scale alone; HUD.Apply hangs it from its host.)
local function ApplyForeign(box, docked)
	if box.handSized then return end
	local saved = Saved(box)
	local active = Active(box)
	ApplySize(box, saved, active)
	local ours = not docked and saved ~= nil and saved.x ~= nil and active
	local given = not docked and not ours and box.given ~= nil and active
	local scale = box.scalable and active and saved and saved.scale or nil
	local lift = box.lift or 0
	-- (At its home by the screen's top or bottom edge: clear of the bars stacked there, Edge.Sink.)
	local sink = not docked and not ours and not given and Edge.Sink(box) or 0
	-- (Hung in one of the game's stacks: clear of our bars standing in for the game's, Edge.Stack.)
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
		-- A home is in UIParent units; anchor offsets are in the frame's own.
		local p, s = box.given, Scaled(box)
		local y = p[4] / s + Rise(p[1]) * lift
		if not Stands(box, p[1], p[2], p[3] / s, y) then
			Clear(box)
			Anchor(box, p[1], UIParent, p[2], p[3] / s, y)
		end
	elseif #box.home > 0 then
		-- Each anchor where the game put it on the screen, at the scale the frame has now.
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

-- A `hang` box stands by its top and grows down while the screen has room under it; where it hasn't (a piece
-- opened near the screen's foot), it grows up instead, standing on the foot, its top as high as it must be. One
-- standing by its foot (let go of low) is the mirror: it grows up, and stands from the screen's top where the room
-- runs out. One taller than the screen keeps its edge. y in the box's own units, as SetPoint takes it.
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
	-- The same side across, by the other edge: "TOPLEFT" stands as "BOTTOMLEFT", "BOTTOM" as "TOP".
	local across = relativePoint:gsub("^TOP", ""):gsub("^BOTTOM", "")
	if across == "CENTER" then across = "" end
	if up then return "TOP" .. point:sub(7), "TOP" .. across, 0 end
	return "BOTTOM" .. point:sub(4), "BOTTOM" .. across, 0
end

-- A window keeps its place as it changes width (its top left corner, as placed), and is kept on the screen across:
-- wider than the room to the screen's right, it stands that much further left while it is, never as a place of its
-- own, so it is back where it was once narrower again (another character's bags). x in the box's own units.
local function Across(box, point, relativePoint, x)
	if not box.window then return x end
	local s, sw = Scaled(box), UIParent:GetWidth()
	local w = box:GetWidth() * s
	local base = relativePoint:find("LEFT") and 0 or relativePoint:find("RIGHT") and sw or sw / 2
	local left = base + x * s - (point:find("LEFT") and 0 or point:find("RIGHT") and w or w / 2)
	box.across = nil
	if left + w > sw then left = math.max(0, sw - w) elseif left < 0 then left = 0 else return x end
	box.across = true   -- standing aside: placed again as it changes width, to come back
	return (left - base + (point:find("LEFT") and 0 or point:find("RIGHT") and w or w / 2)) / s
end

-- Docking: a window that stands beside another (its host), a seam off, on any of its four sides, anchored to it
-- so the engine moves the two together. Every window docks: dragged near a side of another window it docks
-- there. Its entry keeps the side (`dock`: "LEFT", "RIGHT", "TOP", "BOTTOM"; none: its made side; false: free)
-- and, docked to another than its made host, that host's id (`dockTo`).
-- Placed, it takes its side while that has room on the screen and nothing docked to the same host stands there;
-- else it stands past what does, then the other side, then the two across (the roomier first); where nothing
-- fits, wherever most of it shows. Windows docked to one host are seated in the order they opened, so one
-- already open keeps its place and the newcomer finds room.

local SIDES = { "LEFT", "RIGHT", "TOP", "BOTTOM" }
local OTHER_SIDE = { LEFT = "RIGHT", RIGHT = "LEFT", TOP = "BOTTOM", BOTTOM = "TOP" }
local UPRIGHT = { LEFT = true, RIGHT = true }   -- beside it, not over or under it
local STUCK = { TOP = "over ", BOTTOM = "under ", LEFT = "left of ", RIGHT = "right of " }   -- a seat's words, then the host
-- Where a docked piece stands, in words, made once each and kept: "under Objectives", beside its name in Edit Mode.
-- A pair made to dock says its own label ("under the quests"). A dock itself says nothing: the piece stands in its
-- seat, the host's side lights, and the seam lights as it is let go.
local Words = { seats = setmetatable({}, { __mode = "k" }), labels = setmetatable({}, { __mode = "k" }) }
function Words.Title(box)
	local title = box.title
	if type(title) == "function" then title = title() end
	return type(title) == "string" and title or "it"
end
-- (`box`: the piece that stands there. Against a panel of several frames it says the panel's name, not one bar's.)
function Words.Seat(host, side, box)
	if host.edge then return host.says end   -- (the screen's edge says its own words)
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
-- A seat at a housed bar's side, with how it stands there (Hand.Band): "under Bar 1, joined".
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
	-- (Kept with the seat's words: both go when the host's title changes.)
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
-- How a docked window hangs from what it stands beside: by side, then by how the two line up.
local DOCK_POINTS = {
	RIGHT = { TOP = { "TOPLEFT", "TOPRIGHT" }, BOTTOM = { "BOTTOMLEFT", "BOTTOMRIGHT" } },
	LEFT = { TOP = { "TOPRIGHT", "TOPLEFT" }, BOTTOM = { "BOTTOMRIGHT", "BOTTOMLEFT" } },
	TOP = { LEFT = { "BOTTOMLEFT", "TOPLEFT" }, RIGHT = { "BOTTOMRIGHT", "TOPRIGHT" } },
	BOTTOM = { LEFT = { "TOPLEFT", "BOTTOMLEFT" }, RIGHT = { "TOPRIGHT", "BOTTOMRIGHT" } },
}
local DOCK_OFF = { RIGHT = { 1, 0 }, LEFT = { -1, 0 }, TOP = { 0, 1 }, BOTTOM = { 0, -1 } }
local DEPTH = 8            -- windows docked one to another: a chain no longer than this
local opened = 0           -- windows shown so far: the order docked ones are seated in
local made = 0             -- boxes made so far
-- When each box was made and last opened (box -> count): kept here, not on the box, where a window's own fields go.
local seq = { made = setmetatable({}, { __mode = "k" }), opened = setmetatable({}, { __mode = "k" }),
	hosts = setmetatable({}, { __mode = "k" }) }

-- The window it was made to dock to, if any.
local function MadeHost(box)
	local host = box.dock and box.dock.to
	if type(host) == "function" then
		-- (Asked many times a frame while a piece is carried, and nothing a made host is chosen by changes then:
		-- each is asked once a drag.)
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

-- The window a box docks to now: the one it was docked to, else its made one. A piece made with no docking of its own
-- has only the piece you stuck it to (Sticks).
local function RawHost(box)
	local saved = Saved(box)
	if box.nodock then
		if saved and (saved.dockTo or saved.dock ~= nil or saved.along or saved.snug) then
			saved.dockTo, saved.dock, saved.along, saved.snug = nil, nil, nil, nil
			Tidy(box)
		end
		return nil
	end
	-- (Set free, with the one it stood beside still written down, from before Loosen forgot it: it hangs from nothing,
	-- and that one may dock to it.)
	if saved and saved.dock == false and (saved.dockTo or saved.along) then
		saved.dockTo, saved.along = nil, nil
	end
	local stuck = saved and saved.dockTo and HUD.Find(saved.dockTo) or nil
	-- (Stuck to a piece that takes none, `seat = false`, from before it said so: the pairing is dropped. It hangs
	-- where it was made to, or stands at its home. One you set free stays free.)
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
	if host then host.holds = true end   -- (it is looked at as it goes off and comes back: Released)
	return host
end

-- A piece that is switched off or put away holds nothing. What you stuck to it takes its place until it is back
-- (Vacant): it stands where that piece stood, by the corner it was level with, so a row of pieces closes up. Where
-- the place can't be told (a frame of the game's, or one that is gone for good) it stands at its own home.
-- (A piece only hidden for now, the target's frame with no target, is not gone: what is stuck to it stays beside it.)
local function Gone(host)
	return host.retired or not Active(host) or (host.switch ~= nil and host.switch.get() ~= true)
end

-- The same, never through a ring (two windows docked to each other): the one closing it stands free.
local function Host(box)
	local host = RawHost(box)
	if host and not box.window and host ~= MadeHost(box) and Gone(host) then return nil end
	local up, n = host, 0
	while up and n < DEPTH do
		up, n = RawHost(up), n + 1
		if up == box then return nil end
	end
	return host
end

-- A piece that holds others went off or came back: what you stuck to it comes home, or goes back to it.
local function Released(host)
	local gone = Gone(host) and true or false
	if host.heldGone == gone then return end
	host.heldGone = gone
	for _, other in ipairs(boxes) do
		if other ~= host and not other.window and RawHost(other) == host then HUD.Apply(other) end
	end
end

-- The piece whose place `box` takes: the one you stuck it to, switched off, where it is a piece of ours that still
-- has a place. nil otherwise.
local function Vacant(box)
	if box.window or box.leader then return nil end
	local saved = Saved(box)
	if not (saved and saved.dockTo) or saved.dock == false or saved.x then return nil end
	local host = RawHost(box)
	if not host or host == MadeHost(box) or host.foreign or host.retired or not Gone(host) then return nil end
	if host:GetNumPoints() == 0 then return nil end
	return host
end

-- The side it docks on, or nil while it stands free (or has no host).
local function DockSide(box)
	local saved = Saved(box)
	if saved and saved.dock == false then return nil end
	local host = Host(box)
	if not host then return nil end
	if host.edge then return host.edge end   -- (the screen's edge has one side)
	return (saved and saved.dock) or (box.dock and box.dock.side) or "LEFT"
end

-- Stacks. A piece made with `stack` stands nearest its host. The other pieces docked on that side stand past it.
function seq.First(box)
	return box.stack == true
end
-- Whether a `stack` piece takes its room in the stack. It does while it shows. It also does while only its "when it
-- shows" rule hides it (box.gone): the pieces past it keep their places, so nothing moves each time the rule turns.
-- A piece that is switched off, or has nothing to show, gives its room back.
function seq.Stands(box)
	-- (In hand it has left the stack: the pieces past it close up, and open again as it is tried in a seat or lands.)
	if box == dragging and seq.tried ~= box then return false end
	if box.gone and box.kept then return true end
	local shown = box:IsShown()
	return not issecretvalue(shown) and shown == true
end
-- Whether a docked piece takes room: while it shows. A piece made with `comes` (it shows and hides during play,
-- like the threat meter) also does while hidden, so what is docked beside it doesn't move.
function seq.Holds(other)
	if seq.First(other) then return seq.Stands(other) end
	local shown = other:IsVisible()
	if not issecretvalue(shown) and shown == true then return true end
	return other.comes == true and HUD.InLayout(other)
end
-- Whether a piece takes `stack` pieces (info bars) over or under it. A bar docks only where a stack of bars makes
-- sense: the screen's edges, a `host` (the map's column), another bar, a piece made with `bars = true`, and the
-- game's map, chat and damage meter. Not a unit frame, a cast bar or the buffs. (A bar still docks to the piece it
-- was made for.) seq.takes: the answer for each game frame, kept: it is looked up once.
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
-- A `stack` piece taken in hand while it is as wide as the piece it stands on (HUD.DockWide) is its own width again
-- at once: what is carried is what will land. It is placed so the point it was taken by (cx, the screen's pixels) is
-- still on it: where that point lies past its own width, its middle comes under the point. box.lifted: HUD.DockWide
-- gives nothing for it until it is let go.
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
-- Whether `a` is seated before `b` on a host's side: `stack` pieces, then the rest, each in the order they opened.
-- Stack pieces with a place in their stack (seq.Rank) go by it, ahead of any without one.
function seq.Ahead(a, b)
	local fa, fb = seq.First(a), seq.First(b)
	if fa ~= fb then return fa end
	if fa then
		local ra, rb = seq.Rank(a), seq.Rank(b)
		if ra ~= rb then return (ra or math.huge) < (rb or math.huge) end
	end
	return seq.Before(a, b)
end
-- A stack piece's place in its stack: saved.order, kept as it is dropped there. While a piece is tried in a stack
-- (Hand.Try) the stack's pieces go by seq.ranks, its order with the tried one in it.
seq.ranks = setmetatable({}, { __mode = "k" })
function seq.Rank(box)
	local rank = seq.ranks[box]
	if rank then return rank end
	local saved = Saved(box)
	return saved and saved.order
end
-- Called after a `stack` piece was placed, shown or hidden. seq.stood[box] is the host it last stood stacked on. When
-- that changed, the pieces docked to the old host and to the new one are seated again, and each host is announced.
seq.stood = setmetatable({}, { __mode = "k" })
-- The host whose stack it stands in now, or nil.
function seq.StandsOn(box)
	return DockSide(box) and box.dockedOn and seq.Stands(box) and Host(box) or nil
end
function seq.Restack(box)
	local host = seq.StandsOn(box)
	local was = seq.stood[box]
	if host == was then return end
	seq.stood[box] = host
	-- (The game frames at home by the screen's edges stand clear of their stacks: Edge.Sink.)
	if was == Edge.hosts.top or host == Edge.hosts.top or was == Edge.hosts.foot or host == Edge.hosts.foot then Edge.Resink() end
	if was and not was.retired then
		Follow(was)
		Shy:Fire("SHY_HUD_STACK", was)
	end
	if host then
		Follow(host)
		Shy:Fire("SHY_HUD_STACK", host)
	end
	-- (Gone from its stack or back in it: what hangs from it stands in its place or under it again: DockSeat.)
	Follow(box)
end

-- The width the screen's column is made at: the map's panel, the quests and the menu under it. One width, so as
-- they are made (and after a reset) their edges line up to the pixel. Each is yours to size after that.
HUD.COLUMN = 270

-- The height a window docked `tall` takes from its host: as tall as the host on screen, in the window's own units
-- (the two may be drawn at different scales). Nil while its height is its own: free, over or under its host, or not
-- docked so. Whoever sizes a flowing box asks this (Grip.lua's Flow, UI.Window as it is made), so nothing else has to
-- put the height back after the box is placed again.
function HUD.DockTall(box)
	if not (box.dock and box.dock.tall) then return nil end
	local side = DockSide(box)
	if not side or not UPRIGHT[box.dockedOn or side] then return nil end
	local host = Host(box)
	return host:GetHeight() * Scaled(host) / Scaled(box)
end

-- The window a `tall` window stands beside, as tall as it (HUD.DockTall), or nil: the two fold as one (UI.SetFolded).
function HUD.TallHost(box)
	if not HUD.DockTall(box) then return nil end
	return Host(box)
end

-- The piece in hand and what it lines up with (see Hand.Take, further down). sw, sh: the screen's size as it was
-- taken up. rides: the frames that move as one with it (itself, its face, its outline), each { off its left, off its
-- bottom, width, height }; sl, sb: where it stands, said by the drag each step (`at` while that is known), so a
-- rect of any of them is worked out, not asked of the game (Rect).
-- (Every field it takes in a carry stands from the start, false till then: one added later grows the table.)
local Hand = { others = {}, n = 0, held = false, rides = {}, kept = {}, slack = setmetatable({}, { __mode = "k" }),
	at = false, box = false, faced = false, loose = false, l = false, b = false, w = false, h = false, oHost = false, oSide = false,
	sl = false, sb = false, sw = false, sh = false, fx = false, fy = false, fw = false, fh = false,
	hx = false, hy = false, hw = false, hh = false, homeL = false, homeB = false,
	xd = false, yd = false, xg = false, yg = false, xto = false, yto = false,
	lowB = 0, highT = 0, skB = 0, skT = 0, flB = false, flT = false, pushed = false,
	full = { LEFT = {}, RIGHT = {}, TOP = {}, BOTTOM = {} },
	-- wide: the piece in hand stands as wide as a host it is over or under (Skirts). past[side][host]: the height the
	-- other `stack` pieces take on that side of a host, read once for the carry.
	wide = false, past = { TOP = {}, BOTTOM = {} },
	-- game frame -> the panel it stands in with others (HUD.SetBlock): { region, lead, title, n }; panels: by region
	blocks = setmetatable({}, { __mode = "k" }), panels = setmetatable({}, { __mode = "k" }),
	-- a housing's region -> how it was last laid (Hand.Relaid): { points, then each one's two offsets }
	laid = setmetatable({}, { __mode = "k" }),
	-- frame -> its glide while it glides (Glide.lua): Rect reads where it is going.
	shift = setmetatable({}, { __mode = "k" }),
	-- The seat tried (Hand.Try): its side, host and the stack piece it goes before (false: the stack's end), and the
	-- outline's rect. w*: the seat in reach now, tried in `due` seconds. ax, ay, aim: the mouse as last read for its heading,
	-- and how far from the seat it was then. keyed: the keys were brought up for this carry (Escape puts it back).
	-- tKind, wKind: the housing kind the seat is tried as (Hand.Band; false: as the side has it).
	-- aHost, aSide: the host and side the piece stood apart from a step ago (Hand.Band's "apart"), else false.
	tSide = false, tHost = false, tIns = false, tKind = false, tl = 0, tb = 0, tw = 0, th = 0,
	wSide = false, wHost = false, wIns = false, wKind = false, due = 0, ax = 0, ay = 0, aim = 0, keyed = false, why = false,
	aHost = false, aSide = false,
	-- Stack pieces as the carry found them: { host, side, box, h, at } (at: the height of the ones ahead of it), nrows.
	rows = {}, nrows = 0 }
-- What a carry notes of another piece, kept and filled again each carry. Every field is there from the start: one
-- added later grows the table.
-- pd, pa, pf, px: the pads a seat on each side keeps past the seam (Hand.Pads), read once a carry (padded).
-- ll, lb, lw, lh: the border it is lined up by (Hand.Lines). block: its seat and its face are the housing it stands
-- in (grows), read again as the housings are laid.
function Hand.Entry()
	return { box = false, dock = false, line = false, mate = false, shown = false, cover = false, hl = 0, hb = 0, hw = 0, hh = 0,
		l = 0, b = 0, w = 0, h = 0, pl = 0, pb = 0, pw = 0, ph = 0, sb = 0, st = 0, why = false, padded = false, like = false,
		ll = false, lb = 0, lw = 0, lh = 0, grows = false, block = false,
		pd = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false },
		pa = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false },
		pf = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false },
		px = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false } }
end
-- The pads past the seam a seat on each side of e's piece keeps for `box` (Housings.Facing), read once a carry.
-- pd: as the side has it. A bar brought to a housed bar has three seats there instead (Hand.Band): pa inside the
-- host's housing, pf joined to it in a housing of its own, px apart from it by the look's gap. pf false: one seat.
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
-- The seat a bar takes at a housed bar's side, by how far out from that side the hand holds it (t, UIParent units from
-- the seam's seat): the nearest of inside ("attached"), joined ("flyout") and apart. The one held a step ago counts
-- STAY nearer, so it switches once between two close seats.
Hand.BANDS = { "attached", "flyout", "apart" }
Hand.BAND_PADS = { attached = "pa", flyout = "pf", apart = "px" }
Hand.OUT = { BOTTOM = -1, TOP = 1, LEFT = -1, RIGHT = 1 }   -- which way is out from a host's side, along its axis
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
-- The stack rows, made ahead: a carry fills them and makes none. (A stack taller than this offers its end alone.)
for i = 1, 16 do Hand.rows[i] = { host = false, side = false, box = false, h = 0, at = 0 } end
function Hand.Row(host, side, box, h)
	local n = Hand.nrows + 1
	local r = Hand.rows[n]
	if not r then return end
	Hand.nrows = n
	r.host, r.side, r.box, r.h, r.at = host, side, box, h, 0
end
-- Each row's `at`: how tall the rows ahead of it in its stack are, seams and all.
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
-- A seat tried: the fields of the piece's entry it writes, and the entry as it was, to put back (false: none).
Hand.KEYS = { "x", "y", "top", "foot", "along", "snug", "off", "dock", "dockTo", "order", "ax", "ay", "dx", "dy", "over", "kind" }
Hand.back = { had = false, opened = false, on = false, by = false, level = false, hostSnug = false }
for _, key in ipairs(Hand.KEYS) do Hand.back[key] = false end
Hand.along = { false, 0 }
-- A seat in reach waits this long before the pieces round it move (MOTION.slow), and a seat tried is left only this far
-- off: farther than any seat is taken from (REJOIN). Refusals in words, by piece (Hand.Why).
Hand.HOLD, Hand.LEAVE = UI.MOTION.slow, 56
Hand.refusals = setmetatable({}, { __mode = "k" })
-- The screen's edge as the carry notes it: an entry that offers a dock and nothing else. sb, st: how far the `stack`
-- pieces docked there already reach.
function Hand.Edge(e, host, box)
	e.box, e.grows, e.block, e.ll = host, false, false, false
	e.dock, e.line, e.mate, e.shown, e.cover, e.why, e.padded, e.like = false, false, false, false, false, false, false, false
	e.near = false
	e.hl, e.hb, e.hw, e.hh = Rect(host)
	e.dock = e.hl ~= nil
	e.sb, e.st = Hand.past.BOTTOM[host] or 0, Hand.past.TOP[host] or 0
end

-- Where a box `width` by `height` stands on `side` of the rectangle (l, b, w, h), all in UIParent units: its left
-- and bottom, and how the two line up. Beside it, tops level ("TOP"), or feet ("BOTTOM") where tops would take it
-- off the screen's foot; over or under it, left edges level ("LEFT"), or right ("RIGHT") where lefts would take it
-- off the screen's right.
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
	-- (The edge nearer the screen's lines up: a column down the right side is flush with it.)
	local level, left = "LEFT", l
	if (l + w / 2 > sw / 2 or left + width > sw) and l + w - width >= 0 then level, left = "RIGHT", l + w - width end
	return left, bottom, level
end

-- How much of a rectangle is on the screen.
local function Shows(left, bottom, width, height)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local w = math.min(left + width, sw) - math.max(left, 0)
	local h = math.min(bottom + height, sh) - math.max(bottom, 0)
	return math.max(0, w) * math.max(0, h)
end

local function Overlaps(l1, b1, w1, h1, l2, b2, w2, h2)
	return l1 < l2 + w2 - 0.5 and l2 < l1 + w1 - 0.5 and b1 < b2 + h2 - 0.5 and b2 < b1 + h1 - 0.5
end

-- Whether window `a` opened before `b` (by when each was last shown, then by when each was made).
local function Before(a, b)
	local oa, ob = seq.opened[a] or 0, seq.opened[b] or 0
	if oa ~= ob then return oa < ob end
	return (seq.made[a] or 0) < (seq.made[b] or 0)
end
seq.Before = Before

-- Whether `other` hangs from `box`, straight or down a chain. It was seated while it came after `box`, and an
-- opening since turned the order round. `box` hung from it would hang from itself.
local function HangsFrom(other, box)
	local by, steps = other.dockedBy, 0
	while by and steps < #boxes do
		if by == box then return true end
		by, steps = by.dockedBy, steps + 1
	end
	return false
end

-- What a host's edges are to `box`: the panel it stands in with others (HUD.SetBlock: the bars' housing), an adopted
-- frame's housing (the minimap's panel), else what covers the box (ShyDock's deck: its whole column), else the box
-- itself. No `box`: as it stands alone.
local function HostFace(host, box)
	local block = Hand.Block(host, box)
	if block then return block.region end
	if host.foreign then return HUD.HousingOf(host.foreign) or host.foreign end
	return Face(host)
end

-- What a piece docks by, where that isn't its own rect: the panel drawn round a game frame (chat's, the meter's, the
-- map's) or the frame it covers (a deck's column). So two pieces meet border to border. Nil: the piece itself.
function Hand.DocksBy(box)
	if box.foreign then return HUD.HousingOf(box.foreign) end
	return box.cover
end

-- Made to stand as wide as its host, over or under it: a skirt of its host (the info bar under the chat). It turns
-- to its host's other side where its own lies over another piece, and lands first as its host is carried.
local function Skirts(box)
	-- (A bar, `stack`, is as wide as what it stands over or under: always one.)
	if box.stack then return true end
	local wide = box.dock and box.dock.wide
	if type(wide) == "function" then wide = wide(box) end
	return wide and true or false
end
HUD.Skirts = Skirts

-- The width a piece docked `wide` takes from its host: as wide as the host's face on screen (its panel, as it lines up
-- with it), in the piece's own units. Nil while its width is its own: free, beside its host, or not docked so. Asked
-- where `tall` is (Grip.lua's Flow), so a host that moves or changes size takes it along (Follow).
function HUD.DockWide(box)
	local wide = box.dock and box.dock.wide
	if type(wide) == "function" then wide = wide(box) end
	-- (A `stack` piece is as wide as whatever it is docked over or under: a stack is one width. Not in hand: seq.Lift.)
	if box.lifted or (not wide and not seq.First(box)) then return nil end
	local side = DockSide(box)
	if not side or UPRIGHT[box.dockedOn or side] then return nil end
	local _, _, w = Rect(HostFace(Host(box), box))
	if not w or issecretvalue(w) or w <= 0 then return nil end
	return w / Scaled(box)
end

-- A piece the game guards in a fight: a secure one of ours, or a game frame that is protected now.
local function Guarded(box)
	return box.secure or (box.foreign ~= nil and box.foreign:IsProtected()) or false
end

-- The panel `other` stands in with others (HUD.SetBlock), as `box` meets it: its entry, nil where `other` is met as
-- itself. The frames of one panel meet each other as themselves. So does a piece the game guards: hung from the
-- panel, the panel could not be moved in a fight.
function Hand.Block(other, box)
	if not box or box == other then return nil end
	local block = Hand.Followed(other, box) or (other.foreign and Hand.blocks[other.foreign]) or Hand.Group(other, box)
	if not block or Guarded(box) or (box.foreign and Hand.blocks[box.foreign] == block) then return nil end
	return block
end
-- The housing a bar stands in (Shy.Housings), nil while it is away or part way into its drawer.
function Hand.Housing(box)
	local groups = Shy.Housings and Shy.Housings.Groups
	local h = groups and groups.Of(box)
	if not (h and h.root and h.rect) or (h.k or 1) < 1 or not h.frame:IsShown() then return nil end
	return h
end
-- The same for a dock group in one housing (the action bars), met by a window (chat, the meter, the quests): the
-- housing's border, never a row of buttons inside it.
function Hand.Group(other, box)
	if not (Shy.Housings and Shy.Housings.Windowed(box)) then return nil end
	local h = Hand.Housing(other)
	if not h or Shy.Housings.Groups.Of(box) == h then return nil end
	local block = h.block or {}
	h.block = block
	block.region, block.lead, block.group = h.frame, h.root.foreign or h.root, true
	return block
end
-- The same for a housing measured round its pieces (Shy.Housings.Around): on the game's own layouts, the side bars' and
-- the main bar's. (No `group`: bars stacked over the main bar there stand outside it.)
function Hand.Followed(other, box)
	local housings = Shy.Housings
	local h = housings and housings.Around(other)
	if not (h and h.lead) or housings.Around(box) == h or not housings.Windowed(box) then return nil end
	local block = h.block or {}
	h.block = block
	block.region, block.lead = h.frame, h.lead.foreign or h.lead
	return block
end
-- The piece of such a housing that stands at its `side`, for `box` docking there: the bar beside it, so it still stands
-- clear of them all once no housing is drawn. `host` itself where none reaches farther.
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
-- Whether `other` speaks for the panel it stands in.
function Hand.Leads(block, other)
	return block.lead == (other.foreign or other)
end
Words.Block = Hand.Block
-- What `other` is to `box` on the screen: its face, or the panel it stands in. The panel is told by the first of its
-- frames; the rest say nothing (nil).
function Hand.Seen(other, box)
	local block = Hand.Block(other, box)
	if not block then return Face(other) end
	if not Hand.Leads(block, other) then return nil end
	return block.region
end

-- Any piece, ours or the game's, sticks to any other piece's side whenever you carry it: dropped against it, it docks
-- there and goes where that one goes ("Pieces stick together", off: only the pairs made to). Never to a window. A
-- piece the game guards sticks only to another it guards: hung from one it doesn't, that one could not be moved in a
-- fight. Why each is refused: Refused.
local function Sticks(box, other)
	if box.leader or box.nodock then return false end
	-- (One with no mover is moved by its owner. It takes pieces only where it is made a `host`.)
	if (other.window and not box.window) or other.leader or (other.still and not other.host) or other.carried or other.retired then return false end
	if Guarded(box) and not Guarded(other) then return false end
	local grid = core.db.grid
	return not (grid and grid.stick == false)
end

-- Whether `box` may dock to `other`: a window beside windows; a piece made to dock, beside one that offers itself
-- (a `host`); any piece beside any other (Sticks). Never to one that takes none (`seat = false`), but the piece made
-- for it.
-- Whether `other` hangs from `box`, however far down: docked there, `box` would hang from itself.
local function Hangs(other, box)
	local up = other
	for _ = 1, DEPTH do
		up = HUD.HostOf(up)
		if not up then return false end
		if up == box then return true end
	end
	return false
end

local function CanDock(box, other)
	if box.nodock or other == box or Hangs(other, box) then return false end
	if other.edge then return seq.First(box) end   -- (the screen's edge takes `stack` pieces only)
	if other.seatless and other ~= MadeHost(box) then return false end
	-- (A `stack` piece docks only where bars stack: seq.Takes.)
	if seq.First(box) and other ~= MadeHost(box) and not seq.Takes(other) then return false end
	-- (A window made with `dock = false` has no dock: it never docks.)
	-- (One that has a dock docks to another window of ours, or to any piece that takes one: Sticks.)
	if box.window then
		if box.dock == nil then return false end
		if other.window then return not other.foreign end
		return Sticks(box, other)
	end
	if other.window then return false end
	return (box.dock ~= nil and other.host and not (Guarded(box) and not Guarded(other))) or Sticks(box, other)
end

-- The rule that keeps `box` from docking to `other`, in a word; nil where it may. (Asked by the tests: every refusal
-- has a name.)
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

-- A seat you chose: a piece stands on the side you dropped it, where along it you dropped it. One rule for all four
-- sides of every piece. (The one a piece was made for seats it: DockSeat. So does a `host` over and under it for a
-- piece made to dock, where its column stands: the quests under the map, the menu under them.)
local function OwnSeat(box, host, side)
	-- (A `stack` piece is never given an exact seat: it always takes its place in the stack.)
	return host ~= nil and not box.window and not (host == MadeHost(box) and side == (box.dock and box.dock.side or "LEFT"))
		and not seq.First(box) and not host.edge
end

-- Twins: two pieces about the same size (chat and the meter, your frame and your target's). Wherever they stand, each
-- pulls the other level with it: foot to foot, top to top, and as far from the screen's middle on the other side.
-- True where the smaller is at least half of the larger both ways.
function Hand.Like(w, h, ow, oh)
	return math.min(w, ow) >= math.max(w, ow) / 2 and math.min(h, oh) >= math.max(h, oh) / 2
end
-- Near twins: two pieces almost the same size both ways. One dragged beside the other lands on one level.
function Hand.Near(w, h, ow, oh)
	return math.min(w, ow) >= math.max(w, ow) * FEEL.near and math.min(h, oh) >= math.max(h, oh) * FEEL.near
end

-- One place along a host's side for a piece at `at`, `size` long: kept if it is in reach and nearer than the last one
-- kept (Hand.lvTo, lvD). `pull`: what its distance is multiplied by. `most`: the screen's length that way. A place
-- that takes the piece off the screen is none. `guide`: the line lit for it.
function Hand.Level(at, to, size, most, pull, guide, reach)
	local d = math.abs(at - to)
	if d * pull >= (reach or REJOIN) or (size <= most and (to < 0 or to + size > most)) then return end
	if d * pull < Hand.lvD then Hand.lvTo, Hand.lvD, Hand.lvG = to, d * pull, guide end
end

-- Where along a host's side a piece dropped there stands: level with the host's near edge, its far edge or its middle,
-- or with a twin's foot or top (over or under a host: as far out as the twin is on the other side), whichever is
-- nearest within a seat's reach (REJOIN, as across). Out of reach of all it stands where it is. at, size: the piece's,
-- along the side; from, span: the host's; `upright`: the side runs up the screen. Returns the place and the twin's line.
local function AlongSide(at, size, from, span, upright, reach, twin)
	local most = upright and Hand.sh or Hand.sw
	reach = reach or REJOIN
	-- (Held past the screen's edge, it is looked at from where it could stand.)
	at = Hand.Inside(at, size, most)
	Hand.lvTo, Hand.lvD, Hand.lvG = at, reach, nil
	if twin then
		-- Beside a near twin it lands on one level wherever the hand is, so it never hops between levels.
		-- Feet level in the screen's lower half, tops level in the upper.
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
	-- When docking beside a housed piece (e.g. Bar 5 beside the Main Bar housing), also align this piece's
	-- outer border flush with the host housing's outer border top/bottom (or left/right).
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
				-- (The side of it that faces the screen's edge, mirrored. Under or over a host, the host's own ends
				-- come first: this one only where none of them is in reach.)
				local left = e.ll + e.lw / 2 < most / 2
				local line = left and most - e.ll or most - e.ll - e.lw
				if not ends then Hand.Level(at, (left and line - face or line) - inset, size, most, 1, line, reach) end
			end
		end
	end
	return Hand.Inside(Hand.lvTo, size, most), Hand.lvG
end

-- A place kept on the screen: a piece `size` long at `at`, the screen `most` long that way. One longer than the screen
-- is left where it is.
function Hand.Inside(at, size, most)
	if size > most then return at end
	return math.max(0, math.min(at, most - size))
end

-- How far a piece `under` a `slack` host (box.dockSlack) may stand off its seat and still be in it: anywhere from the
-- host's foot up to its top, as `tall` (the host's height) allows. Returns the nearest bottom to `bottom` there, given
-- the seat's bottom under the host's foot.
local function Slack(host, side, seatB, tall, bottom)
	if not (host.dockSlack and side == "BOTTOM") then return seatB end
	return math.max(seatB, math.min(seatB + tall, bottom))
end

-- The piece in hand, and what it lines up with: every other piece where it stands as the drag begins (nothing else
-- moves meanwhile), taken once (Hand.Take) so a step asks the game for none of it. What rides on the piece moves
-- with it and is in no list. Each entry: box, its face's rect (l, b, w, h), its host face's (hl, hb, hw, hh) and
-- what it is to the piece: `line` (it lines up with it), `dock` (it may dock to it), `mate` (made to dock to it,
-- standing apart: pl, pb, pw, ph its own rect), `shown` (its outline is up: it is measured to). fx, fy, fw, fh: the
-- piece's face off its own corner, and the face's size; hx, hy, hw, hh: its host face the same way. (Hand itself
-- is made further up: Beside reads the screen's size from it.)

-- Of the pieces made to dock to `box` and standing apart from it, the one it is nearest to joining, were its bottom
-- left at left, bottom: that piece, how far `box` is from where it would stand to have the piece in its made seat,
-- and that left and bottom. (Read from Hand: Snap has taken it.)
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
			-- (Where it would stand, the two may line up by their other edges: worked out once more from there.)
			sl, sb = Beside(fl + ml, fb + mb, fw, fh, side, pw, ph)
			if other.dock and other.dock.offset then
				local ox, oy = other.dock.offset(other, box, side)
				if ox then sl = fl + ml + ox end
				if oy then sb = sb + oy end
			end
			ml, mb = ml + pl - sl, mb + pb - sb
			-- (Under a slack host the piece may stand anywhere from its foot to its top: the host moves no more than that asks.)
			if box.dockSlack and side == "BOTTOM" then mb = math.max(mb - fh, math.min(mb, 0)) end
			local d = math.max(math.abs(ml), math.abs(mb))
			if not best or d < best then mate, best, bestL, bestB = other, d, left + ml, bottom + mb end
		end
	end
	return mate, best, bestL, bestB
end

-- Whether a seat lies over another piece that is up, asked of the game (nothing is in hand): as Hand.Over. `box`
-- itself, its host, what hangs from it, a window and a piece that is part of another don't count.
local function Lies(box, host, l, b, w, h)
	for _, other in ipairs(boxes) do
		-- (Up with nothing in it, a pet's frame with no pet: nothing is drawn there, so nothing is in the way.)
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

-- How far what is docked on `side` of `box` (over or under it) reaches past it, seams and all: the room `box` keeps
-- from a host of its own on that side, so the two land as one body. By the side each is made for, not where it
-- stands now: the room is there for it to stand in.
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

-- The side a skirt of `host` has to take: `host` stands over or under a host of its own itself, pushed home, with
-- no room between the two. So the skirt stands on the side away from that one. In hand, by the seat the carry shows
-- now; at rest, by what was kept as it was let go (`snug`). Nil where the skirt's side is its own.
-- Pushed home on the screen's foot or top (Hand.Edges: Hand.pushed in hand, saved.snug "FOOT" or "TOP" at rest), the
-- skirt stands on the side away from that edge.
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

-- Where a box `width` by `height` (UIParent units) stands docked, asking for `side`: its left and bottom, the side it
-- takes, how it lines up (Beside) and what it hangs from (its host, or a window docked to it already). `exact`: on that
-- side of the host whatever stands there. Nil while the host can't be measured.
local Seat = { depth = 0 }
local function DockSeat(box, side, width, height, exact)
	local host = Host(box)
	-- (A host over or under that its own rule hides takes no room: what hangs from it on the same side stands in its
	-- place, against the piece it hangs from. Shown again, it takes its place back: seq.Restack.)
	local n = 0
	while host and not host.edge and not host.foreign and not UPRIGHT[side] and host.dockedOn == side and Host(host)
		and n < DEPTH and host ~= dragging do
		local shown = host:IsShown()
		if issecretvalue(shown) or shown then break end
		-- (A `comes` piece keeps its place while hidden: nothing drops into it.)
		if host.comes == true and HUD.InLayout(host) then break end
		host, n = Host(host), n + 1
	end
	local hl, hb, hw, hh = Rect(HostFace(host, box))
	if not hl then return nil end
	if exact then
		local by, l, b, w, h = host, hl, hb, hw, hh
		local block = Hand.Block(host, box)
		if not UPRIGHT[side] and not (block and block.group) then   -- (a group's housing is round its stack already)
			-- (Stand past any `stack` pieces on this side of the host, so a docked piece never lands on top of them.)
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
	-- A skirt (made as wide as its host, over or under it). Its side is said in one place:
	--   its host stands on a host of its own itself (pushed home, Hand.Forced): the side away from that one
	--   the side you put it on by hand (its entry's `dock`): that one, whatever stands there
	--   else the side it was made for; standing still, where that lies over another piece, its host's other side,
	--   or it stays where neither is clear. Carried along with its host it keeps its side: nothing turns it but a push.
	local skirt = not box.window and not host.host and not UPRIGHT[side] and Skirts(box)
	local forced = skirt and Hand.Forced(host)
	local saved = skirt and Saved(box)
	local looks = skirt and not (saved and saved.dock) and not (dragging and HUD.Riding(box))
	-- The pieces already docked to the same host: on the screen, and seated before this one (seq.Ahead).
	-- (Kept in a scratch of this depth, filled in place: seats are asked every frame a piece is carried.)
	Seat.depth = Seat.depth + 1
	local S = Seat[Seat.depth] or { taken = {}, order = {}, best = {} }
	Seat[Seat.depth] = S
	local taken, nt = S.taken, 0
	for _, other in ipairs(boxes) do
		-- (A `stack` piece hidden only by its rule keeps its room: seq.Stands. The piece in hand has left its seat, but
		-- for the seat it is tried in, where it takes the room its outline shows.)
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
	-- Turned to the host's other side by a push: there whatever stands there, past what stands on that side already
	-- (the farthest out), so the two stack and never lie on each other.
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
	-- (Docked to a piece of the screen's column, the map's panel or the menu under it, it keeps to its side however
	-- little room is left there, and lays itself out shorter. Turned over its host, it would lie on the map. Beside
	-- one, it takes the other side where its own has no room. A bar (`stack`) has nothing to lay out shorter: where
	-- its side runs off the screen (a layout with the map low in the corner, or on the floor's middle) it stands on
	-- the other, over the map.)
	if host.host and (UPRIGHT[side] or (box.stack and not host.edge)) then
		order[2], no = OTHER_SIDE[side], 2
	elseif skirt then
		-- (Over its host or under it, never beside it.)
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
		-- Past what stands on that side already, nearest first.
		for k = 1, nt do
			if got then break end
			local t = taken[k]
			if t.side == s then got = Seat.Try(S, s, t.box, t[1], t[2], t[3], t[4]) end
		end
		if got then break end
	end
	Seat.depth = Seat.depth - 1
	local best = S.best
	-- (Nothing kept past the answer: the scratch holds no piece.)
	S.box, S.host = nil, nil
	for i = 1, nt do taken[i].box = nil end
	if got or S.most then return best[1], best[2], best[3], best[4], best[5] end
end

-- One side tried for DockSeat: true where it fits, clear of the others and open (S.best holds it). Nothing fits: S.best
-- keeps the seat clear of the others where it can be, then wherever most of it shows.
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

-- Hung from what it stands beside (DockSeat): the matching corners, a seam off. box.dockedOn is the side it stands
-- on, box.dockedBy what it hangs from.
-- Sized by a handle, it may stand along that side off the edge it lined up with: saved.along = { edge, offset }, the
-- edge it keeps level with its host's ("LEFT" or "RIGHT" over or under it, "TOP" or "BOTTOM" beside it) and how far
-- off that it stands, UIParent units (box.alongNow while the handle is in hand).
local function ApplyDocked(box, side)
	-- (The screen's scale is read once for the whole seat, as a carry reads it: every piece measured asks it.)
	if not carry.ui then
		carry.ui = UIParent:GetEffectiveScale()
		local ok, err = pcall(ApplyDocked, box, side)
		carry.ui = nil
		if not ok then error(err, 0) end
		return
	end
	local s = Scaled(box)
	-- (A size that can't be read now, sized off the game's secret frames: its own side, lined up by its left.)
	local w, h = box:GetWidth(), box:GetHeight()
	local fx, fy, bw, bh, fw, fh = 0, 0, nil, nil, nil, nil
	local by = Hand.DocksBy(box)
	if by then
		local bl, bb, rw, rh = Rect(box)
		if bl then
			local fl, fb, rfw, rfh = Rect(by)
			if fl then fx, fy, bw, bh, fw, fh = fl - bl, fb - bb, rw, rh, rfw, rfh end
		end
	elseif HUD.ArtPads and not (issecretvalue(w) or issecretvalue(h)) then
		-- (A housed flyout docks by its housing's art: art to art, a seam apart.)
		local al, ab, ar, at = HUD.ArtPads(box, side)
		if al then fx, fy, bw, bh, fw, fh = -al, -ab, w * s, h * s, w * s + al + ar, h * s + ab + at end
		-- (Note the pads it was seated by. Housings' Lay seats it again only when they change.)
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
	-- (Past the piece in hand, tried in its seat: it stands where it will, by the screen. Hung from the piece the
	-- mouse moves, it would go where the mouse takes that. It is hung from it as that lands, Hand.Landed.)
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
	if along and not DOCK_POINTS[took][along[1]] then along = nil end   -- (it took a side the other way round)
	if along then level = along[1] end
	local dockOx, dockOy
	if not along and box.dock and box.dock.offset and anchor == MadeHost(box) then
		dockOx, dockOy = box.dock.offset(box, anchor, took)
		if dockOx then level = "LEFT" end
	end
	local pair, off = DOCK_POINTS[took][level], DOCK_OFF[took]
	-- (The seam in whole screen pixels: the piece's edge then falls between pixels just as its host's does, so the two
	-- are drawn the same way and the seam shows the same in every dock.)
	local seam = HUD.Seam()
	local x, y = off[1] * seam / s, off[2] * seam / s
	if along and UPRIGHT[took] then y = y + along[2] / s elseif along then x = x + along[2] / s end
	if dockOx then x = x + dockOx / s end
	if dockOy then y = y + dockOy / s end
	-- (Where a piece's visible face differs from its anchor box, e.g. a deck's 1px base under its column,
	-- shift the anchor so the face's corner lands at the seam, not the anchor's.)
	if fw then
		if pair[1]:find("LEFT", 1, true) then x = x - fx / s
		elseif pair[1]:find("RIGHT", 1, true) then x = x - (fx + fw - bw) / s end
		if pair[1]:find("BOTTOM", 1, true) then y = y - fy / s
		elseif pair[1]:find("TOP", 1, true) then y = y - (fy + fh - bh) / s end
	end
	-- (Over or under its host with a skirt of its own between the two: it stands off by the skirt, the two one
	-- body. Pushed home (saved.snug) it stands on the host itself, and the skirt turns to its other side.)
	if not UPRIGHT[took] and not (saved and saved.snug) then
		local room = Between(box, OTHER_SIDE[took])
		if room > 0 then y = y + off[2] * room / s end
	end
	box.dockedLevel = level
	-- (A face that is no frame: hung from the frame it stands on, HUD.HangFrom.)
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
		-- (A frame by now: hung as it is, with nothing asked of it again.)
		if box.plain and box.SetPointBase then box:SetPointBase(pair[1], face, pair[2], x, y)
		else box:SetPoint(pair[1], face, pair[2], x, y) end
	end
	-- (New on the side of its host that faces the host's own, or gone from it: the host makes room for it now, or
	-- closes up.)
	local faces = anchor.dockedOn and not UPRIGHT[anchor.dockedOn] and OTHER_SIDE[anchor.dockedOn]
	if faces and (anchor ~= wasBy or took ~= wasOn) and (took == faces or (anchor == wasBy and wasOn == faces))
		and anchor ~= dragging and not Busy(anchor) then
		HUD.Apply(anchor)
	end
end

-- How wide a window docked beside its host may be before it meets another piece of the screen, or the screen's
-- edge, in UIParent units: measured outward from where it hangs, across the rows from its top down `tall` (UIParent
-- units; its own height left out). Windows come and go over the screen: they don't count, nor `own` (a piece that hangs
-- from it, as the debuffs from the buffs). Nil while it doesn't stand beside its host. Whoever lays out rows in a
-- docked window asks this, and makes them no wider (the buffs by the map).
function HUD.DockRoom(box, tall, own)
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
		if other ~= box and other ~= anchor and other ~= own and not other.window and other.dockedBy ~= box and Visible(other) then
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

function HUD.Apply(box)
	if Edge.late[box] then return end   -- (the game is laying it: Edge.Rejoin places it after)
	if Busy(box) then
		waiting[box] = true
		return
	end
	-- (Placed again on its way: where it is drawn now is noted, so it glides on from there, Glide.lua.)
	if Hand.shift[box] and HUD.GlideBefore then HUD.GlideBefore(box) end
	-- (Left off the screen with Shift: it may stand there. Any other place, and it is held on the screen again.)
	if not dragging then
		local kept = core.db.hud[box.id]
		local off = kept ~= nil and kept.off == true
		if off ~= (box.slack ~= nil) then Hand.Loose(box, off) end
	end
	if box.foreign then
		-- (Sized by its handle: the handle alone sizes and places it until it is let go, Grip.lua. What is docked to
		-- it goes along.)
		if box.handSized then
			if Follow then Follow(box) end
			return
		end
		-- Docked, a game frame hangs from its host as ours do: its size and scale as ever, its place the host's side.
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
		if Follow then Follow(box) end
		return
	end
	-- (A piece its owner places: nothing saved places it.)
	if box.placeFn then
		box.placeFn(box)
		if Follow then Follow(box) end
		return
	end
	-- Part of a piece in hand: it hangs from it for the drag, and is placed again as it is let go of.
	if box.leader and dragging and Lead(box) == dragging then return end
	-- (Part of another piece, nothing of its own counts: an entry from before, or another layout's.)
	local saved = not box.leader and Saved(box) or nil
	local scale = saved and saved.scale or box.givenScale or 1
	if math.abs(box:GetScale() - scale) > 0.0001 then
		box:SetScale(scale)
		Shy:Fire("SHY_HUD_SCALED", box)
	end
	box.edged = nil   -- (set again below while it stands at its made home clear of an edge's stack)
	local side = DockSide(box)
	if side then
		box.lastDock = side   -- the side the player had it on, for docking it again (HUD.Dock)
		box.vacant = nil
		ApplyDocked(box, side)
	elseif Vacant(box) then
		-- In its host's place: its own docking corner on the host's same corner, as far along as it stood.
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
		-- (It stood between its host and the host's own: the host closes up.)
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
	if Follow then
		Follow(box)
		if seq.First(box) then seq.Restack(box) end
	end
end

function HUD.Update(box)
	if box.holds then
		-- (Switched off or on again, what was stuck to it glides home or back, over the time a piece fades.)
		local gone = Gone(box) and true or false
		if (box.heldGone or false) ~= gone then
			Hand.turning = box
			Hand.Glide(Hand.Release, Hand.Fade(gone))
		else
			Released(box)
		end
	end
	if box.foreign then return end   -- Blizzard shows and hides its own frames
	-- A piece shows as play draws it. In Edit Mode one that was asked for comes up too (Show.Asked: a piece of the
	-- screen, its group, a pick, a find), but a window, a piece its own header drags (HUD.DragHandle) and one whose
	-- content another piece shows (`away`).
	local away = box.awayFn ~= nil and box.awayFn() == true
	Samples.asking = box
	-- (Switched off, its panel's On: hidden in play, whatever its addon draws of it.)
	local plays = box.shownFn() and not (box.switch ~= nil and box.switch.get() ~= true)
	-- (Up for play with nothing in it just now, a target's frame with no target: nothing of it is drawn.)
	local draws = plays and not (box.emptyFn ~= nil and box.emptyFn() == true)
	Samples.asking = nil
	local asked = not box.window and not box.ownDrag and not away and Show.Asked(box)
	local show = plays or asked
	-- Under the world map at full screen nothing of the HUD shows; a window is its player's to open.
	if covered and not box.window then show = false end
	-- (Away by its "when it shows" rule, Visible.lua: hidden for good, so it takes no click. box.kept: it would show
	-- but for that rule, so a `stack` piece keeps its room, seq.Stands. Only a `stack` piece asks it.)
	if box.stack then box.kept = show and true or false end
	if box.gone and not unlocked then show = false end
	box.up = show and true or false
	-- Traced in Edit Mode: play draws it, or it was asked for.
	box.traced = (show and (draws or asked)) and true or false
	-- Its mover follows (`away` can change while Edit Mode is open), and knows whether there is anything of the
	-- piece under it: play's, or its sample.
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
		-- Only as it changes: the game refuses even a show of what is already up when it guards it, in a fight. A
		-- window the game guards (Busy) that has to change in one waits for its end, Hand.Flush. (The flight master's
		-- stays up inside the game's window, so the game's window opening in a fight shows it without us.)
		if (box:IsShown() and true or false) ~= box.up then
			if Busy(box) then
				waiting[box] = true
			else
				-- (Going, with the gamepad's navigation on it: let go of first, UI.PadLetGo.)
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
	-- (A `stack` piece shown or hidden: the pieces that share its host's side are seated again. They glide over the
	-- time a piece fades. One hidden by its "when it shows" rule keeps its room, so nothing moves for it.)
	if Follow and seq.First(box) and not box.secure then
		-- (Only as it comes or goes while it stays docked: a piece docked or set free elsewhere moves as that says.)
		local on, was = seq.StandsOn(box), seq.stood[box]
		if (on == nil) ~= (was == nil) and box.dockedOn and DockSide(box) and Host(box) then
			Hand.turning = box
			Hand.Glide(Hand.Restack, Hand.Fade(on == nil))
		else
			seq.Restack(box)
		end
	end
end

-- Edit Mode: the veil, the grid over it (Grid.lua), snap guides, toolbar

-- The veil: black over the world while you arrange, so the world steps back and your pieces stand out on it. The
-- lowest frame there is: every piece and window, ours and the game's, stands over it. The world, its nameplates
-- and the words over heads are under it.
local overlay = CreateFrame("Frame", nil, UIParent)
overlay:SetAllPoints()
overlay:SetFrameStrata("BACKGROUND")
overlay:SetFrameLevel(0)
overlay:Hide()
overlay.strength = 0.5
overlay.veil = overlay:CreateTexture(nil, "BACKGROUND", nil, -8)
overlay.veil:SetAllPoints()
Theme.Paint(overlay.veil, 0, 0, 0, overlay.strength)
-- How strong the veil lies now. Nil: it is away.
function HUD.Veil()
	if not overlay:IsShown() then return nil end
	return overlay.strength * overlay:GetAlpha()
end

-- Guides shown while a box is snapped to something: the line it lands on, at full strength. Children of UIParent
-- so they also show over Edit Mode.
local guides = CreateFrame("Frame", nil, UIParent)
guides:SetAllPoints()
guides:SetFrameStrata("DIALOG")
local guideV, guideH = guides:CreateTexture(nil, "ARTWORK"), guides:CreateTexture(nil, "ARTWORK")
Theme.Paint(guideV, UI.colors.hot)
Theme.Paint(guideH, UI.colors.hot)
guideV:SetWidth(2)
guideV:Hide()
guideH:SetHeight(2)
guideH:Hide()
-- The seat: where a dragged box goes if it is let go of now, drawn while it is within reach of its home. Docking
-- where it was made to, it says so. The beckon: fainter, where a piece apart from its pair would join it again.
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

-- Shown or hidden, told only as that changes: these are asked on every frame of a drag. (Everything that shows or
-- hides one of them comes through here.)
function guides.Lit(frame, on)
	if frame.up == on then return end
	frame.up = on
	frame:SetShown(on)
end

-- (Laid again only where it changed: a drag asks for the same seat frame after frame.)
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

-- The guide lines at x across and y up (nil: none that way), set only where they changed.
function guides.At(x, y)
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
	-- (Put away, a line is laid in full when it next shows: the screen may have changed size meanwhile.)
	if x == nil then guideV.at = nil end
	if y == nil then guideH.at = nil end
	guides.Lit(guideV, x ~= nil)
	guides.Lit(guideH, y ~= nil)
end

-- The side of the host a piece in reach would join, lit along its length (side nil: put away). Laid only as it
-- changes.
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

-- The moment a piece docks: the seam between it and its host lights along its length, holds a moment and fades,
-- once, with a soft click. No words: that is the whole of it. Made the first time a piece docks.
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
	-- In the seam, as long as the two stand side by side.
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

-- The rail's frame. LayoutBar.lua dresses it, lays what is on it and places it; here it is made, shown with the
-- mode and dragged.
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

-- Nothing snaps or sticks now: Shift is held, or Edit Mode is open with its own Snap box off (Grid.lua).
function HUD.Free()
	-- (Taken up from code: kept to the mouse, or lining up only while its owner says so.)
	if keeps and dragging and (keeps == true or not keeps()) then return true end
	-- (Its owner takes the drop now, a bar opening a gap for it: no seat is shown or taken.)
	if dragging and dragging.claimFn and dragging.claimFn() then return true end
	local grid = Shy.Grid
	if grid and grid.Free then return grid.Free() end
	return IsShiftKeyDown()
end

function HUD.GridStep(v)
	if IsShiftKeyDown() then return v end
	return Round(v, GRID / 2)
end

-- Box rectangle in UIParent units: left, bottom, width, height. Nil when it can't be read.
function Rect(box)
	local k = Hand.at and Hand.rides[box]
	if k then return Hand.sl + k[1], Hand.sb + k[2], k[3], k[4] end
	-- (A game frame's stand-in forwards each method: its frame is asked straight.)
	local f = box.foreign or box
	local left, bottom, width, height = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
	if left == nil or bottom == nil or width == nil or height == nil then return nil end
	if issecretvalue(left) or issecretvalue(bottom) or issecretvalue(width) or issecretvalue(height) then return nil end
	local s = Scaled(box)
	-- (Gliding to its place, Glide.lua: where it is going, not where it is on its way.)
	local g = Hand.shift[box]
	if g then return left * s - g.vx, bottom * s - g.vy, width * s, height * s end
	return left * s, bottom * s, width * s, height * s
end

-- What stands on the screen for a box, and so what its edges are: the border its look draws, the one Meet joins
-- by. Snapping, sizing, docking and seats all go by it, for ours and the game's alike:
--   the panel an addon draws round a game frame (HUD.SetHousing: the minimap's, chat's, the meter's)
--   the frame its mover covers (HUD.Cover: a deck's column)
--   the look fitted inside the box (UI.LookOutline: a border under a head, say)
--   else the box.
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

-- A piece's whole window, border and all: its line runs round it, its fade covers it and a click anywhere on it
-- picks the piece. One rule for every piece, ours and the game's:
--   what its def says (`extent`: a frame or a region, or a function giving one), where the window is bigger than
--   the box: tabs over it, a head, a housing nothing else tells of
--   else its face: the panel drawn round a game frame (HUD.SetHousing), the frame it covers (HUD.Cover)
--   else the frame its handles stand on (HUD.Grip's `over`: a housing of its own)
--   else the box.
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

-- Where a box's home has it, for a box this wide and tall: left and bottom in UIParent units. The home is
-- its default position, an adopted frame's given one, or the game's own single anchor on the screen; nil
-- where there is none to work out.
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
			-- (Clear of the bars on the screen's edges, unless it is the game's own anchors that are asked for.)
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

-- Whether a frame that shows is in sight: not faded out.
function Hand.Lit(frame)
	local alpha = frame:GetEffectiveAlpha()
	return not issecretvalue(alpha) and alpha >= 0.05
end

-- The skirt of the piece in hand: what is docked straight under it or over it and goes where it goes (the info bar
-- under the chat). The two land as one body: lowB is how far that reaches under the piece's foot, highT over its
-- head, seams and all. flB, flT: the skirt may turn to the piece's other side (made as wide as its host and seated
-- by the core, not stuck there by hand). skB, skT: how tall it stands there, seam and all. Read once as the piece
-- is taken up, by the side each is on when nothing pushes it off (where it rides, carried).
function Hand.Skirt(box, bl, bh)
	Hand.lowB, Hand.highT, Hand.skB, Hand.skT, Hand.flB, Hand.flT, Hand.pushed = 0, 0, 0, 0, false, false, false
	if not bl then return end
	-- (Every one docked to it counts, however far out it stacks: what it hangs from may be another of them.)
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
	-- (It hangs from the piece's host face: where that is not the piece's own rect, the body reaches that much less or more.)
	if Hand.skB > 0 then Hand.lowB = math.max(0, Hand.skB - Hand.hy) end
	if Hand.skT > 0 then Hand.highT = math.max(0, Hand.skT + Hand.hy + Hand.hh - bh) end
	-- (Left pushed home on the screen's edge, it is taken up so: the skirt stays turned till it is pulled clear.)
	local saved = Saved(box)
	local was = saved and not DockSide(box) and saved.snug
	if (was == "FOOT" and Hand.flB) or (was == "TOP" and Hand.flT) then Hand.pushed = was end
end

-- Whether the skirt has room on the piece's other side, the piece itself seated with its bottom at db on `side` of
-- a host (or at the screen's edge): on the screen there, past a skirt that stands there already (it stacks on, as
-- the info bar under chat goes over the one on chat's head). What else stands there doesn't refuse it: a push always
-- lands the piece, as any seat is taken whatever stands in it.
function Hand.Room(db, side)
	if side == "TOP" then return db + Hand.hy + Hand.hh + Hand.skT + Hand.skB <= Hand.sh end
	return db + Hand.hy - Hand.skT - Hand.skB >= 0
end

-- How far past the body's seat the hand has to push before the piece lands itself: till the piece's own edge is
-- within SNAP of its own line, as any edge snaps to a line. Never less than PUSH. lift: the skirt's height.
function Hand.Need(lift)
	return math.max(PUSH, math.abs(lift) - SNAP)
end

-- Where the piece in hand lands over ("TOP") or under ("BOTTOM") a host, its skirt between the two: first as one
-- body, the skirt's far edge a seam off the host. Pushed on (Hand.Need) the piece lands itself and the skirt turns
-- to its other side, where it has room; it stays so until pulled back to within SNAP of the body's seat (`was`:
-- it stood so a step ago). db: the piece's own seat, bottom: where the hand has it.
-- Returns the seat's bottom, whether the piece lands itself (snug), and how far the hand is from the pair: from the
-- nearer of the two seats, so a push on its way to landing the piece still counts as near.
function Hand.Body(side, db, bottom, was)
	-- (Docked by its panel, what hangs from it starts at the panel's edge: its whole height counts.)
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

-- Every other piece as `box` sees it, taken now (see Hand, above). `held`: for the whole drag or sizing, till
-- Hand.Drop; else for one Snap. What hangs from the piece (docked to it, however far down, or led by it) is in
-- none of the lists: it moves with it.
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

-- What the piece in hand shows and docks by, off its own corner: read as it is taken, and again as that changes shape.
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

-- The border the piece in hand is lined up by, off its own corner (lx, ly, lw, lh): its face, or the housing a bar
-- heads. What is docked over or under the bar stands in that housing too, and is counted as its skirt (lowB, highT):
-- padB and padT are how far the housing reaches past the skirt's end.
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

-- The border e's piece is lined up by (e.ll, lb, lw, lh): its own edges, or those of the housing it stands in, given
-- once by the housing's first piece (e.ll false for the rest). Pieces in one housing with `box` line up by their own.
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

-- The other pieces as `box` sees them: Hand.others.
function Hand.Others(box)
	local made = MadeHost(box)
	-- The sides taken already: a piece docked there, or the piece's own host on the side it hangs from. Hand.full
	-- [side][piece], read once for the carry. (What rides along is in none.)
	local full = Hand.full
	for _, taken in pairs(full) do
		for k in pairs(taken) do taken[k] = nil end
	end
	-- Any piece lands past the `stack` pieces that stand on a host's side already: how tall those are, by host.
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
			-- (One that would dock to this box, however far down, can't be its host. One docked to it rides along.)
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
				-- (Up with nothing in it, a pet's frame with no pet: nothing is seen there, so it offers no seat and
				-- no line, and is in nothing's way. The piece this one was made for keeps its seat: the debuffs go
				-- under the buffs with no buff up.)
				-- (One of several game frames in a panel, the bars in their housing: the panel's edges are the seat
				-- and the lines, told once, by the first of them. The rest stand behind it.)
				local block = Hand.Block(other, box)
				local drawn = other.traced ~= false and not (block and not Hand.Leads(block, other))
				-- (A `stack` piece offers another no seat while it stands in a stack: that one joins the stack, by the
				-- stack's host.)
				local dock = (drawn or other == made) and not hosted and CanDock(box, other) and not (stacks and seq.stood[other])
				local line = drawn and not rides and not other.still and not other.carried and not other.leader and not other.window
				local mate = other.dock ~= nil and not other.foreign and MadeHost(other) == box and not DockSide(other)
					and CanDock(other, box) and not Busy(other)
				local m = other.mover
				local shown = not rides and m ~= nil and m:IsShown() and Visible(m)
				-- (A piece up on the screen that a seat would lay this one over: a seat clear of them comes first.
				-- A window floats over pieces; what is part of another counts as that one; a deck's face is its
				-- column, and what stands in it counts itself.)
				-- One faded out of sight is not up (as the game's swing bars, stood in for).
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
					-- (Up on the screen and no seat for this one: why not, in a word, said as it is laid over it.)
					e.why = not dock and drawn and not hosted and not rides and not box.window and not other.window
						and HUD.Refused(box, other) or false
					if dock then
						e.hl, e.hb, e.hw, e.hh = Rect(HostFace(other, box))
						e.dock = e.hl ~= nil
						if not (block and block.group) then   -- (a group's housing is round its stack already)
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
	-- The screen's top and bottom, for a piece that may dock there.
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

-- The housings were laid again while a piece is carried (a row opened for it, or it wears its own now), or the piece in
-- hand changed shape: their borders and its own are read again.
Hand.refit = false
function Hand.Grown()
	if not Hand.refit then return end
	Hand.refit = false
	-- (Only then: its size stays the one it was taken at, so its face and border must too. Read at every step, a
	-- piece that flows to another shape on the way would line up by its new face and its old size.)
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

-- Whether a face at l, b, w wide and h tall would lie over another piece that is up: over it by more than a seam
-- both ways (a seam's touch is no more than standing beside it). `host` doesn't count, nor what rides along.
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

-- What moves as one with the piece in hand, off its corner, read where it stands now (Hand.rides).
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
-- (A window turned over its header lays itself out again: what rides on it is read again at the next step.)
Shy:On("SHY_HUD_TURNED", function(box)
	if Hand.box ~= box then return end
	-- (Looked at again next frame, the mouse still or not: turned, it may go where its other side kept it from.)
	Hand.at, Hand.loose, Hand.refit, Hand.again = nil, true, Hand.held == true, Hand.held == true
end)

-- The nearest line within reach, each way, for the face at Hand.l, Hand.b: how far, where the face's left or bottom
-- goes, the guide.
-- (The reach is the hand's: Hand.Pace. The line it stood on a step ago reaches STAY farther and counts STAY nearer:
-- between two lines close together it goes from one straight to the other, once.)
function Hand.Reached(d, held, reach)
	if held then
		if d > reach + STAY then return nil end
		return d - STAY
	end
	if d >= reach then return nil end
	return d
end
-- The reach of a strong line: a share of a seat's at this speed. The one it stands on (`held`) keeps it as a seat does.
function Hand.Strong(held)
	local reach = math.max(FEEL.rejoinSlow, Hand.rejoinR * FEEL.border)
	return held and math.max(reach, FEEL.hold) or reach
end
-- (A line that would take the face off the screen is none. Hand.across, up: the face's size.)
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

-- A carry starts: no speed yet (the first step reaches as far as any), no line or rail held.
-- (The screen's scale is read once a carry: Hand.Scale.)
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

-- The hand's speed, from the cursor each frame of the carry (x, y: GetCursorPosition's), smoothed over the last few
-- frames; and the reach that gives lines (Hand.snapR) and seats (Hand.rejoinR).
-- free: nothing lines up now (HUD.Free). The speed starts again, so the first step that lines up reaches as far as
-- any: Shift let go, an owner that says yes again, or the piece let go of.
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

-- A piece on a seat or a line keeps the axis it isn't moved along. After a step's lining up (l, b: where it stands),
-- that axis is put back where the rail runs. A seat it is brought to comes first: the rail never keeps it from one.
-- A clear pull across (farther at speed), or a move that is no more one way than the other, breaks it away. Standing
-- on a seat or a line, a rail is laid from there (kept while one is laid already). x, y: the cursor's.
-- A window has no rail: it is placed from the hand afresh every frame (KWin's adjustWindowPosition and tldraw's
-- BoundsSnaps work it out from the raw pointer each time), so it never lags behind the hand and then leaps to it as a
-- rail breaks.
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
		-- (Nor is it held out from under the hand: the hand leaving the piece's edge breaks it too.)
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
	-- (In a seat the rail runs from where it stands now: pulled off, it keeps that seat's line.)
	if seated or (not Hand.railed and (Hand.xto or Hand.yto)) then
		Hand.railed, Hand.rx, Hand.ry, Hand.rl, Hand.rb = true, x, y, l, b
	end
	return l, b
end

-- The screen's foot and top for a piece with a skirt. The body lands first, its skirt a seam in from the edge. Pushed
-- on, it holds there: no other line takes it. Once the piece's own edge is within SNAP of the edge (Hand.Need) it
-- lands itself there and its skirt turns to its other side, where it has room; pulled back to within SNAP of the
-- body's line the two are one body again. Nothing lies between the two places. A skirt with no room to turn holds
-- the body however far it is pushed. left: the piece's; dy, fh: its face's bottom off its own, and its height.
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

-- What Snap shows, set as it ends: the seat and the beckon where marked (off where not), the guide lines.
local function Shows(seatOn, beckonOn, x, y, joined)
	if not seatOn then guides.Lit(seat, false) end
	if not beckonOn then guides.Lit(beckon, false) end
	if not joined then guides.Join(nil) end
	guides.At(x, y)
end

-- box.docking, kept in the box's own two tables: it is worked out on every frame of a drag.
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

-- The bars in hand brought to chat or the damage meter standing apart: their housing lands a seam off the window's
-- border, level with its foot, top or middle, and the window docks to them there as they are let go of (box.rejoin,
-- Hand.pair: the housing's root, the side of it the window takes, the edge the two keep level and how far off it).
-- `was`: the window it stood by a step ago, which keeps it a little longer. Returns where the bars' corner goes, how
-- far that is and the housing's rect there; nil with none in reach.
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
					-- (The window at the housing's right, then at its left.)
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
-- Whether another housing carried along would lie over the window, the bars' corner at l, b.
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

-- Where a dragged box at (left, bottom) should stand. Within reach of its home it goes home (box.homing:
-- let go of now it is no longer a box the player placed). Else its face lines up with the screen's middle
-- and edges and with other pieces' faces, side to side or a seam apart; else the grid. In hand, it reads the
-- other pieces as they were taken (Hand), and asks the game for nothing more.
local function Snap(box, left, bottom, width, height)
	-- (The seat it stood in a step ago, if any: it keeps it against another as near.)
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
	-- Not yet a seam from where it stood in its seat: it is still in it, whatever else is near.
	local at = box.leftSeat and box.leftAt
	box.stays = nil
	if at and at[1] and math.abs(left - at[1]) < SEAM and math.abs(bottom - at[2]) < SEAM then
		box.stays = true
		Shows(false, false)
		return left, bottom
	end
	local sw, sh = Hand.sw, Hand.sh
	local others = Hand.others
	-- (The nearest place a piece apart from its pair would join it: beckoned to while nothing is in reach.)
	local callD, callL, callB

	-- A window: within reach of a side of another window it docks there (box.docking = { side, host }), and its
	-- home is that side, not a place of its own. Its made host comes first; never one docked to it in turn. Every
	-- seat reaches as far (REJOIN): docking takes no aim, and the piece stands in the seat while it is in reach.
	-- A piece: the same beside a piece that offers itself, and beside any piece at all (Sticks). There it docks on the
	-- side it is dropped against, level with that side's near edge, middle or far edge (OwnSeat, AlongSide), and the
	-- outline says where: box.docking[4] = { the edge it keeps level with its host's, how far off it }.
	-- A side with a piece docked on it already is taken (Hand.full): the seat is at the end of that row.
	local declared = box.dock
	-- (The face's place and size off the box's: what lies over another piece, or lines up, is the face.
	-- A piece whose visible panel is a `cover` over a 1px anchor, like ShyDock's deck, docks by its cover.)
	local dx, dy, fw, fh = 0, 0, width, height
	if Hand.faced then dx, dy, fw, fh = Hand.fx, Hand.fy, Hand.fw, Hand.fh end
	local ddx, ddy, dfw, dfh = 0, 0, width, height
	if Hand.byFace then ddx, ddy, dfw, dfh = dx, dy, fw, fh end
	local faceL, faceB = left + ddx, bottom + ddy
	-- A piece with a home (not made to dock and not a stack bar) returns home when brought within reach of it,
	-- rather than sticking to a neighbour that stands a seam off its home (the deck under the map).
	local hl, hb = Hand.homeL, Hand.homeB
	if not box.dock and (width ~= Hand.w or height ~= Hand.h) then hl, hb = HomeAt(box, width, height) end
	-- (box.homeReach: its owner's reach for it, where a piece is meant to find its way back from farther.)
	local reach = box.homeReach or SEAT
	-- (Pulled well clear of the home it was taken from, it is let go of that: brought back, it goes home as ever.)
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
		for i = 1, Hand.n do
			local e = others[i]
			-- (One docked to this box, however far down, can't be its host: Hand leaves those out.)
			if e.dock then
				local other = e.box
				local ol, ob, ow, oh = e.hl, e.hb, e.hw, e.hh
				do
					-- (The screen's edge: its one side, an exact seat.)
					local edge = other.edge
					for s = 1, #SIDES do
						local side = SIDES[s]
						local isMate = other == made and side == own
						local yours = not box.window and not isMate
						local chosen = yours and not edge
						local dl, db, level = Beside(ol, ob, ow, oh, side, dfw, dfh)
						if other == made and declared and declared.offset then
							local ox, oy = declared.offset(box, other, side)
							if ox then dl, level = ol + ox, "LEFT" end
							if oy then db = db + oy end
						end
						-- (A `stack` piece lands past the `stack` pieces that stand there already.)
						if side == "BOTTOM" then db = db - e.sb elseif side == "TOP" then db = db + e.st end
						-- (One that would wear a housing of its own there seats past its host's, as it lands: Housings. A
						-- bar at a housed bar's side is inside, joined or apart by where the hand holds it: Hand.Band.)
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
						-- (The rows of a stack there stand as the side has it, whatever seat the hand picks at its end.)
						if e.pd[side] and not UPRIGHT[side] then rowsDb = rowsDb + out * e.pd[side] end
						local d, off, snug, spans, line
						-- (Over or under it with a skirt between the two: the body lands first, Hand.Body.)
						local stood = wasSnug and other == wasHost and side == wasSide
						if chosen and Hand.full[side][other] and not box.stack then
							-- (Something is docked on that side already: no seat there. The end of that row has one.
							-- A `stack` piece still docks there: the pieces on that side move under it.)
						elseif chosen then
							-- (Against that side for at least half of the shorter of the two, where the hand has it: a
							-- corner brushing past is no seat.)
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
								-- Level with the host's near edge, middle or far edge, within as far along as across.
								at, line = AlongSide(at, size, lo, span, upright, math.max(FEEL.align, Hand.rejoinR), upright and e.near)
								Hand.hFrom, Hand.hSpan = nil, nil
								local far = at + size / 2 > lo + span / 2
								off = far and (at + size) - (lo + span) or at - lo
								-- (Ranked by how far off the side it is: the side you bring it to is the one you aim at.)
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
							-- (A window held against a side of another, along it for half the shorter of the two, is in
							-- reach of its seat there wherever along the side the hand has it: it lands in that seat. Only
							-- how far off the side it is counts, so each of two windows docks to the other alike.)
							-- It docks where the hand has it along that side, not at one set place on it: only how far off the
							-- side it is counts, and it is never moved along the side more than FEEL.align, to be level with
							-- the host's near edge, middle or far edge (AlongSide). Nothing jumps it there from afar (KWin's
							-- window snapping lines edges up only once they are this close; tldraw's bounds snapping is the
							-- same per axis), and so each of two windows docks to the other alike.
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
									-- (Level with the end Beside would pick anyway: nothing kept, so it keeps picking it, as the
									-- host moves or is sized: right edges level once lefts would take it off the screen.)
									if math.abs(off) < 0.01 and level == was then off = nil end
								else
									across = nil
								end
							elseif isMate and not (from and from[1] == side and from[2] == other) then
								-- Re-docking to its own made host needs no exact corner aim: overlapping by half the narrower side suffices.
								local at, size, lo, span = faceL, dfw, ol, ow
								if upright then at, size, lo, span = faceB, dfh, ob, oh end
								if math.min(at + size, lo + span) - math.max(at, lo) >= math.min(size, span) / 2 then
									along = 0
								end
							end
							d = across and math.max(across, along) or nil
						end
						-- A piece that will stand as wide as this host (the screen's edge, or a skirt over or under any
						-- host) lands at the host's left, wherever along the side it is held. Only how far it is from
						-- the side counts. It has to lie along the host for half of the narrower of the two.
						-- (Between a host and a piece that hangs from it stands the host's stack. A `stack` piece brought
						-- there joins that stack, by the host: the piece's own side there is no seat for it.)
						-- (Nor is a side you pick with no room between it and the screen's edge.)
						-- (DockSide: one let go keeps the side it hung from in its fields, and hangs from nothing.)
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
							-- (The seat it was taken from holds it only a seam's width: pulled off, it comes away at once.
							-- Another band there is another seat.)
							local held = from and from[1] == side and from[2] == other
								and (not band or (pad or 0) == (e.pd[side] or 0))
							-- (A `stack` piece over or under a stack has a seat before each piece in it too: Hand.Between.)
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
							-- One reach for every seat: the pair's, a host's and one you choose. No seat is refused for
							-- what stands there: on a full screen most would be. Of the seats in reach, one that lays it
							-- over no other piece comes before one that does; then the nearest.
							-- (A window lies over pieces, and other windows, by nature. The pair's own seat is kept room
							-- for by the plan that made the pair. A piece docked `tall` stands as tall as its host.)
							-- (A seat tried keeps it farther than it took it: Hand.LEAVE. The reach is the hand's, Hand.Pace;
							-- the seat it stands in keeps it FEEL.hold at least, however slow the hand.)
							local reach = held and SEAM or (seq.tried == box and other == Hand.tHost and side == Hand.tSide
								and ins == Hand.tIns) and Hand.LEAVE
								or ((other == wasHost and side == wasSide) or mate) and math.max(Hand.rejoinR, FEEL.hold) or Hand.rejoinR
							-- (A window's seat is taken from FEEL.windowIn and kept to FEEL.windowOut (more STAY), whatever
							-- the hand's speed: a fixed zone, a little more to leave than to take (mutter's edge
							-- resistance takes 16 toward a window, KWin's and Openbox's 10; Compiz holds half again as far
							-- as it attracts), so it never jumps far and never flickers as the hand slows to let go. Tried there
							-- (Hand.Try) it is kept no farther: Hand.LEAVE is a piece's. Shift held
							-- lines it up with nothing.)
							if box.window and not held then
								local tried = seq.tried == box and other == Hand.tHost and side == Hand.tSide and ins == Hand.tIns
								reach = (tried or (other == wasHost and side == wasSide)) and FEEL.windowOut or FEEL.windowIn
							end
							if d < reach and band == "apart" and not ins then
								-- (Apart: no dock. It stands free there if no seat is in reach: Hand.aHost.)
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
		-- Pulled well clear of the seat it was taken from, it is let go of that: brought back, it docks as any does.
		if fromD and fromD >= REJOIN then box.leftSeat = nil end
		if fSide then
			box.docking = Hand.Docking(box, fSide, fHost, fLevel, fOff)
			-- (Pushed home past its skirt: it lands itself, and is kept so.)
			box.docking.snug = fSnug or false
			box.docking.ins = fIns or false
			box.docking.kind = fKind or false
			Hand.pushed = false
			-- (Where it would stand, in words, for Edit Mode's tab on it: "under Objectives". Nothing else says it. Tried
			-- there, what that turns to another side is said too: Hand.said. At a housed bar: "under Bar 1, joined".)
			box.docking.words = fMate and Words.Label(declared) or fKind and Words.Band(fHost, fSide, box, fKind)
				or Words.Seat(fHost, fSide, box)
			if seq.tried == box and Hand.said and fHost == Hand.tHost and fSide == Hand.tSide and box.docking.ins == Hand.tIns then
				box.docking.words = Hand.said
			end
			-- (Docked `tall` beside it, it will stand as tall as its host: the outline shows it so.)
			local tall = declared and declared.tall and UPRIGHT[fSide]
			-- (fSpans: it will stand as wide as its host there, and the outline is that wide.)
			Mark(seat, fl, tall and fOb or fb, fSpans or dfw, tall and fOh or dfh)
			-- The host's side it joins lights along its length. (The screen's edge is lit just inside the screen.)
			if fHost.edge then
				guides.Join(fSide, fOl, fSide == "TOP" and guides.JOIN - fOh or Hand.sh - guides.JOIN, fOw, fOh)
			else
				guides.Join(fSide, fOl, fOb, fOw, fOh)
			end
			-- (Level with a twin across the screen, the line they share is lit.)
			local up = UPRIGHT[fSide]
			Shows(true, false, not up and fLine or nil, up and fLine or nil, true)
			return fl - ddx, fb - ddy
		end
		-- Held apart from a housed bar, with no seat in reach: it stands free there, the look's gap off the host's housing.
		-- The outline and the tab say so ("under Bar 1, apart"); let go, it lands there undocked.
		if aHost then
			Hand.aHost, Hand.aSide = aHost, aSide
			Hand.why = Words.Band(aHost, aSide, box, "apart")
			Mark(seat, aL, aB, dfw, dfh)
			Shows(true, false)
			return aL - ddx, aB - ddy
		end
		-- (Laid over a piece with no seat for it: why not, for Edit Mode's tab on it.)
		Hand.why = Hand.Why(left + dx, bottom + dy, fw, fh)
	end

	-- The bars brought to chat or the meter: the window docks to them there.
	if Hand.held and #Hand.pairs > 0 then
		local other, l, b, hl, hb, hw, hh = Hand.Pair(left, bottom, wasMate)
		if other then
			box.rejoin = other
			Mark(seat, hl, hb, hw, hh)
			Shows(true, false)
			return l, b
		end
	end
	-- A host brought to a piece made to dock to it, standing apart: the two join again, the piece on its made side, and
	-- the host lands where that puts it (box.rejoin, docked as it is let go of).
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

	-- (From here on it is the border that lines up: a bar's is its housing's.)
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
	-- (With a skirt under or over it: the body's lines too, and the push that lands the piece itself.)
	local low, high = Hand.lowB + Hand.padB, Hand.highT + Hand.padT
	local skirted = low > 0 or high > 0
	if skirted then Hand.Edges(left, dy, fh) end

	-- Other pieces, except `still`, carried and led ones (they move with their host) and windows: edge on edge,
	-- or beside one, touching or a seam apart (whichever is nearer).
	for i = 1, Hand.n do
		local e = others[i]
		if e.line and e.ll then
			local ol, ob = e.ll, e.lb
			local right, top = ol + e.lw, ob + e.lh
			if skirted then
				-- (Its skirt a seam off the other's top, or foot.)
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
			-- (A twin pulls from farther: level with it, or as far out on the screen's other side.)
			if e.like then
				local l, r = sw - right, sw - ol - fw
				Y(ob, ob, Hand.Strong(ob == Hand.onY))
				Y(top - fh, top, Hand.Strong(top - fh == Hand.onY))
				X(l, l, Hand.Strong(l == Hand.onX))
				X(r, sw - ol, Hand.Strong(r == Hand.onX))
			end
		end
	end

	-- The grid's lines (Grid.lua): the face's left, right or middle on one within reach. Only where nothing above
	-- is in reach that way: lining up with what is there matters more.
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

	-- Nothing in reach: it stays where it was let go. (A line in reach is lit: the piece lands on it. No second
	-- outline says so.)
	-- (What you see of it stays on the screen. With Shift, above, it goes where you take it.)
	local l, b = Hand.xto or Hand.Inside(Hand.l, fw, sw), Hand.yto or Hand.Inside(Hand.b, fh, sh)
	Shows(false, beckoned, Hand.xg, Hand.yg)
	return l - dx, b - dy
end

-- Whatever is docked to `host` is placed against it again: it moved, changed size, or was placed anew, so a
-- side may have run out of room or the tops may now take a window off the screen's foot.
-- They are seated in the order they opened, so each finds room past the ones before it.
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

-- Stood with its bottom left corner at left, bottom (UIParent units). `corner`: anchored by that corner instead, where
-- it stands then: a frame that sizes itself round what it holds (a game frame's Layout) grows away from it.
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

-- Whether a piece stands low on the screen: its middle under the screen's.
local function Low(box)
	local _, bottom, _, height = Rect(Face(box))
	return bottom ~= nil and bottom + height / 2 < UIParent:GetHeight() / 2
end

-- "SHY_HUD_MOVED" is said only once a box stands otherwise than when it was last said: its rect, its scale or its
-- saved place. A box taken in hand ("SHY_HUD_MOVING") is said again as it is let go, whatever it did. Whatever
-- places boxes without a word (another layout, the screen laid out again) forgets what was said.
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
	-- An adopted frame keeps Blizzard's scale until it is given one.
	if not box.foreign or box.scaled then saved.scale = box:GetScale() end
	if DockSide(box) then
		-- Docked, its place is its host's side: back against it.
		HUD.Apply(box)
	else
		saved.x, saved.y, saved.over = box:GetLeft(), box:GetBottom(), box.over
		-- A piece that folds stands by its top and grows down; let go of low on the screen, by its foot, growing up.
		-- (A window that turns over its header stands by its foot while it does: UI.WindowFold.)
		local low
		if box.foldTurns then low = HUD.TurnedUp(box) else low = (box.hang or box.folds) and Low(box) or false end
		saved.foot = low or nil
		saved.top = box.hang and not low and box:GetTop() or nil
		Edge.Keep(box, saved)
		-- Onto the edge it holds from here. (One that hangs, dragged by its bottom edge: by its top, with room under it.)
		if box.hang then HUD.Apply(box) else Edge.Seat(box, saved) end
		-- (A `stack` piece that left its host: the pieces it stood over are seated again.)
		if seq.First(box) then seq.Restack(box) end
	end
	Told.Moved(box)
	if box == selected then Bar.Readout() end
end

-- Docked on `side` of `host` (Snap's box.docking, the menu, HUD.Dock; nil: the one it has): no place of its own is
-- kept. Its made host on its made side is no entry at all. `chose`: put there by hand, a skirt keeps that side even
-- where it is the one it was made for: nothing turns it after but its host pushed home.
-- Its entry written for a seat on `side` of `host`, as Dock keeps it. Nothing is placed: Dock and a seat tried in hand
-- (Hand.Sit) write the same. kind: how it stands with a housed bar, as the hand picked it (Hand.Band; nil: kept).
function Hand.Write(box, side, host, along, snug, chose, kind)
	local saved = Keep(box)
	saved.x, saved.y, saved.top, saved.along = nil, nil, nil, along
	saved.planned = nil   -- (a layout's own dock says so after writing it: Docks.Apply)
	if kind then saved.kind = kind end
	-- (snug: pushed home past its skirt, it stands on its host itself.)
	saved.snug, saved.off = snug or nil, nil
	Edge.Drop(saved)
	host = host or RawHost(box)
	if host then host = Hand.Outer(host, side, box) end
	saved.dockTo = (host and host ~= MadeHost(box)) and host.id or nil
	chose = chose and host ~= nil and not UPRIGHT[side] and Skirts(box)
	saved.dock = (saved.dockTo or chose or side ~= (box.dock and box.dock.side or "LEFT")) and side or nil
	-- (Put by hand between its host and what that stands on, pushed home: the host makes room for it again.)
	if chose and DockSide(host) and host.dockedOn == OTHER_SIDE[side] then
		local kept = Saved(host)
		if kept then kept.snug = nil end
	end
end

-- A seat tried while the piece is in hand. Held in reach of a seat a moment (Hand.HOLD), the piece is seated there
-- as Dock would seat it: its entry, its place in the order and in its stack. The layout that seats every piece seats
-- the rest round it, and they glide there (HUD.Glide), so what you see is what the drop gives. Only the piece itself
-- is not placed: it stays in hand, held at the seat by Snap. Pulled out of reach, its entry is put back and the rest
-- glide back. Brought to another seat and held, they glide on. Let go, it lands where it was tried, and nothing moves.
-- Hand.NONE stands for a field the entry didn't have.
Hand.NONE = {}
Hand.sides = setmetatable({}, { __mode = "k" })   -- the side each docked piece stood on before a seat was tried
Hand.SIDE_RANK = { TOP = 0, BOTTOM = 100 }        -- stack places: the pieces over a host, then the ones under it
Hand.said = false
Hand.wl, Hand.wb, Hand.ww, Hand.wh = 0, 0, 0, 0      -- where it stood as it was taken up
Hand.cancel = false

-- The seats before each piece of a stack: where the one in hand stands before row r, and how far that is. Returns the
-- nearest of those and the stack's end (d, db): how far, its bottom, and the piece it goes before (false: the end).
-- A seat before row r is reached at the seam ahead of r: the mouse within a quarter of the piece's height of that
-- seam, past the seam's own width. Over the middle half of a row there is none, so that row can take what is dropped
-- on it (a bar joining a bar goes by the mouse too).
-- The seat it was taken from is the one exception: brought back to where it stood, it opens again.
-- `here`: this side of this host held it a step ago, before `wasIns`; that seat keeps it against another as near.
-- rowsDb: the end seat's bottom as the side has it, the rows' base (db may be a band's: Hand.Band).
function Hand.Between(e, side, d, db, left, dl, bottom, height, spans, here, wasIns, rowsDb)
	local host = e.box
	rowsDb = rowsDb or db
	local base = side == "BOTTOM" and rowsDb + e.sb or rowsDb - e.st
	local best, at, ins = d - ((here and not wasIns) and STAY or 0), db, false
	local _, my = GetCursorPosition()
	local rows, middle, band = Hand.rows, my / UIParent:GetEffectiveScale(), SEAM / 2 + height / 4
	-- (Its own seat: before the nearest row that stood past it.)
	local own, ownAt = false, math.huge
	if host == Hand.oHost and side == Hand.oSide then
		for i = 1, Hand.nrows do
			local r = rows[i]
			if r.host == host and r.side == side and r.at < ownAt and seq.Ahead(dragging, r.box) then own, ownAt = r, r.at end
		end
	end
	for i = 1, Hand.nrows do
		local r = rows[i]
		-- (Before the first row at the screen's edge there is no seam to hold: the mouse there is at the edge, and the
		-- stack's end is the seat.)
		if r.host == host and r.side == side and not (host.edge and r.at == 0 and r ~= own) then
			local rb = side == "BOTTOM" and base - r.at or base + r.at
			-- (Under a host the seam ahead is over the seat; over a host, under it.)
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

-- Laid over a piece that has no seat for it: that piece's name and why, "Player: no bar docks there". False: none.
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

-- Places in the stack of `host`, for its pieces that stand (Hand.rows) and the one in hand, which goes before `ins`
-- (false: at the end of `side`): seq.ranks.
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

-- The places seq.ranks holds, kept in each piece's entry (saved.order) as whole numbers, and let go.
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

-- Seated in the seat it is tried in: its entry as Dock writes it, kept to put back. `ins == box`: the seat it was taken
-- from, its entry as it was. kind: as the hand picked it at a housed bar (Hand.Band; false: as the side has it).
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
	-- (A piece that turns to its host's other side for it is said in the seat's words: "under Map, Quests goes over it".)
	Hand.said = false
	for _, other in ipairs(boxes) do
		local was = Hand.sides[other]
		if was and other.dockedOn and other.dockedOn ~= was and Host(other) == host and DockSide(other) then
			Hand.said = Words.Seat(host, side, box) .. ", " .. Words.Title(other) .. " goes " .. STUCK[other.dockedOn] .. "it"
			break
		end
	end
end

-- Its entry as it was before it was tried; `quiet`: nothing is seated again (it lands next, and that seats it).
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

-- The seat wanted (Hand.w*) becomes the one tried: the one tried before is let go of first. None wanted: none tried.
-- Said on the bus: "SHY_HUD_PREVIEW" (box, host or nil, the host tried before or nil), inside the glide, so whatever
-- arranges round it (the console's column) glides with it.
function Hand.Seat()
	local box = dragging
	if not box then return end
	Hand.sat = false   -- (what rides on it is seated anew round a seat tried or left)
	local was = seq.tried == box and Hand.tHost or nil
	if was then Hand.Unseat(box) end
	local host = Hand.wHost
	if host then Hand.Sit(box, host, Hand.wSide, Hand.wIns, Hand.wKind) end
	Shy:Fire("SHY_HUD_PREVIEW", box, host or nil, was)
end

-- A piece glides: the carry's notes of where it stands go with it, so the seats offered are where it will be.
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

-- A piece shown or hidden, or switched on or off: how long what moves for it glides. As long as a piece fades in,
-- or out (Visible.lua).
function Hand.Fade(out)
	local V = Shy.Visible
	if not V then return nil end
	return out and V.OUT or V.IN
end
-- What HUD.Update glides, for the piece in Hand.turning: no function made each time.
function Hand.Restack() seq.Restack(Hand.turning) end
function Hand.Release() Released(Hand.turning) end

-- What the game guards, placed as a fight ends: each waited for it (HUD.Apply, HUD.Update).
function Hand.Flush()
	for box in pairs(waiting) do
		waiting[box] = nil
		HUD.Apply(box)
		HUD.Update(box)
	end
end

-- The seat the piece in hand was taken from closes up: what stood past it takes its room.
function Hand.Close()
	local box = dragging
	if not box then return end
	local host = Host(box)
	if seq.First(box) then
		seq.Restack(box)
	elseif host then
		Follow(host)
	end
	-- (Said as a seat let go of is: whatever arranges round it closes up inside the same glide.)
	Shy:Fire("SHY_HUD_PREVIEW", box, nil, host)
end

-- After a preview changes the screen (Hand.Seat), re-read destination rects for pieces Glide skips (foreign Edit Mode
-- frames) or whose cover changes size (a deck whose column shrinks for the previewed bar).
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

-- The wanted seat tried now (or none: the one tried let go of).
function Hand.Try()
	if not dragging then return end
	Hand.Glide(Hand.Seat)
	Hand.Refresh()
	Hand.wHost, Hand.wSide, Hand.wIns, Hand.wKind = false, false, false, false
end

-- After each step of a carry: which seat is in reach (Snap's), and whether it was held long enough to try it. A seat
-- is tried once the mouse has been in reach of it for Hand.HOLD without heading away: each MOTION.aim pixels the mouse
-- moves, it must have come no farther from the seat, else the wait starts over. A sweep across the screen tries
-- nothing. Out of reach of every seat, the one tried is let go of at once, before the piece moves off it.
function Hand.Intent(box)
	local d = box.docking
	local side, host, ins, kind = false, false, false, false
	if d then
		side, host, ins, kind = d[1], d[2], d.ins or false, d.kind or false
	elseif box.stays and box.leftSeat then
		-- (Back where it was taken from: its own seat, which opens again.)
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

-- Each frame while a seat waits to be tried: the wait counted down (Hand.due, seconds left), nothing else.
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
	-- Seated last among what is docked there: it finds room past what stands there already.
	opened = opened + 1
	seq.opened[box] = opened
	Tidy(box)
	HUD.Apply(box)
	Told.Moved(box)
	if box == selected then Bar.Readout() end
end

-- Let go of within reach of its home (Snap): the place the player gave it is dropped, so it stands at
-- its home again and whoever arranges the screen has it back.
-- (Home is its own place: a piece you docked somewhere comes off that too. Only a piece not made to dock has a home
-- to go to, so a dock it has is one you gave it.)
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
-- A piece that moves itself (box.carryFn): the one in hand, and where the press was (screen pixels).
local Own = { box = nil, x = 0, y = 0 }

-- The screen's lock (HUD.SetLocked) is the one lock: out of Edit Mode every piece stays where it stands and the
-- size it is. Edit Mode still arranges them. A window is no piece of the screen and nothing holds it, nor a box
-- made `free`.
local function Holding()
	return core.db.locked == true and not unlocked
end
local function Held(box)
	return Holding() and not box.window and not box.free
end

-- The look of a piece being arranged, shared with Edit Mode's own frames (ShySkin dresses them with it). Every
-- piece is treated the same: a line round its whole window in the accent's bright tone with a dark edge on both
-- sides, a dark fade over what it draws, and its name in its middle. An empty place has a card where the fade
-- would be. Under the mouse the fade lightens. Picked, the fade lifts off, it glows and shows where it is held: its
-- panel names it.
--   local o = Shy.HUD.Overlay(frame, { label = "Title" })   -- the line on `frame`, its name on a layer over it
--   o:Look("idle" | "empty" | "hover" | "picked")   o:SetShown(on)   o:Say(words)   o:Fit(region)   o.label
local Overlay = {}
Overlay.__index = Overlay
-- Nothing here reads by luck of what is behind it. WIDE: the line, the accent lit at full strength. EDGE: the dark
-- edge on both its sides. OFF: how far it stands off a piece that shows itself. SHADE: the fade over what a piece
-- draws, black, by its state. FACE_A: an empty place's card, the look's face. GLOW: how far a picked piece's light
-- reaches. FADE: the seconds it all takes to come up. PICKED: the level a picked mover
-- stands at.
local LINE = { WIDE = 2, EDGE = 1, EDGE_A = 0.9, OFF = 3, FACE_A = 0.6, GLOW = 12, GLOW_SLICE = 20, GLOW_A = 0.45,
	FADE = UI.MOTION.fade, PICKED = 9000, SHADE = { idle = 0.55, hover = 0.3, picked = 0 },
	FILL = { idle = 0, empty = 0, hover = 0.12, picked = 0 } }
local RAISE = 20                 -- frame levels a hovered or picked mover rises

-- The names of the pieces being arranged, on a layer over every outline. They are laid together (Plate.Lay,
-- further down): each in the middle of its piece, none cut, none touching another.
--   SIZE: a window title's. TALL: a name's line. FIT: the room a name keeps each side in its piece. GAP: what two
--   names keep apart. BACK: the chip a name stands on above or below its piece (how far it reaches past the words).
local Plate = { SIZE = UI.HEAD.window.text, TALL = 18, FIT = 2, GAP = 4, LEVEL = 300, all = {}, order = {}, items = {}, at = {},
	dirty = false, BACK = { x = 8, y = 3, a = 0.92 }, WAYS = { "CENTER", "ABOVE", "BELOW" } }
Plate.layer = CreateFrame("Frame", nil, UIParent)
Plate.layer:SetAllPoints()
Plate.layer:SetFrameStrata("HIGH")
Plate.driver = CreateFrame("Frame")
-- (Out of Edit Mode no name is up: the names are put away as it closes, and laid again as it opens.)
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

-- The picked piece stands over the rest in one frame of the look (Focus, further down). GROUND, BOX: the levels the
-- frame and a raised piece of ours take in STRATA, over every outline and every name. TOP: the last level of a strata.
-- MARGIN: how far past the piece's window the frame stands, the same on every side. (Its ground: UI.GROUND.focus, none.
-- Only its edge is drawn: what the piece holds shows as it is, the game's frames and the cards in a deck too.)
-- TAB: its name tab (how tall, the room each side of its words and between them, the levels it and its button
-- stand over the piece's outline, the size of the words beside the name, how tall its button is; band and corner:
-- how far a side handle takes the mouse either side of the border and how big a corner handle's square is, where
-- the handles don't say (HUD.GripReach); clear: what the tab keeps past those). TWICE: the seconds two clicks may be
-- apart to be one double click. TOUCH: two outlines that overlap by no more than this only touch.
local Focus = { STRATA = "HIGH", GROUND = 400, BOX = 402, TOP = 9999, MARGIN = 6, TWICE = 0.35, TOUCH = 6,
	n = 0, raised = {}, asides = 0, aside = {}, turn = 0, nest = { due = false, list = {} },
	TAB = { tall = 26, pad = 9, gap = 10, rise = 20, over = 60, more = 11, button = 22, band = 6, corner = 20, clear = 2 },
	ORDER = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" } }

-- A frame's strata and level, set the way the game sets a held one's: let go, set, held again. Held, it keeps them
-- whatever its parent takes: a mover on its piece, the tab on the frame.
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
	-- (Every field an outline keeps is named here, most of them empty: the table is made at its size once and does
	-- not grow as its piece is first laid. A piece in a group adds the group's fields: Plate.Groups.)
	local o = setmetatable({ parts = {}, lines = {}, darks = {}, rim = {}, frame = frame, fill = nil, said = nil, box = nil,
		state = nil, was = nil, off = nil, bare = nil, out = nil, round = nil, face = nil, shade = nil, hidden = nil,
		aside = nil, over = nil, plate = nil, label = nil, tagFont = nil, tagged = nil, l = nil, b = nil, w = nil,
		h = nil, laid = nil, fits = nil, way = nil, under = nil }, Overlay)
	local function Add(t)
		o.parts[#o.parts + 1] = t
		return t
	end
	o.fill = Add(frame:CreateTexture(nil, "BACKGROUND", nil, -6))
	o.fill:SetAllPoints()
	for i = 1, 4 do
		o.lines[i] = Add(frame:CreateTexture(nil, "BORDER"))
		o.rim[o.lines[i]] = true
	end
	-- (The line's dark edge and the card are made as the outline first shows: Dress.)
	frame:HookScript("OnShow", function() o:Dress() end)
	-- (Named: it has words. Plate.order: where it stands among the names, the first made first.)
	if opts.label then
		o.said, o.box = opts.label, opts.box
		Plate.all[#Plate.all + 1] = o
		Plate.order[o] = #Plate.all
		frame:HookScript("OnShow", Plate.Dirty)
		frame:HookScript("OnHide", function()
			Plate.Shown(o, false)
			Plate.Hold(o, false)
			Plate.Dirty()
		end)
		frame:HookScript("OnSizeChanged", Plate.Dirty)
		-- (`late`: a piece's outline is made with the piece, its name only once it is first up.)
		if not opts.late then o:Named() end
	end
	o:Look("idle")
	if frame:IsShown() then o:Dress() end
	return o
end

-- The dark edge on both sides of the line, and the fade or the card (under the wash a hover or a pick lays). An
-- outline is made with its piece: these wait until it first shows.
function Overlay:Dress()
	if self.face then return end
	local frame, to = self.frame, self.over or self.frame
	local function Add(t)
		self.parts[#self.parts + 1] = t
		if self.hidden or self.aside then t:Hide() end
		return t
	end
	self.face = Add(frame:CreateTexture(nil, "BACKGROUND", nil, -7))
	self.face:SetPoint("TOPLEFT", to, "TOPLEFT")
	self.face:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT")
	for i = 1, 4 do
		local dark = Add(frame:CreateTexture(nil, "BORDER", nil, -1))
		Theme.Paint(dark, 0, 0, 0, LINE.EDGE_A)
		self.darks[i] = dark
		self.rim[dark] = true
		if self.bare then dark:Hide() end
	end
	-- (The line already stands where it is: only its dark edge is laid beside it.)
	if self.round == to and self.out then
		Overlay.Ring(self.darks, to, self.out - LINE.EDGE, LINE.WIDE + 2 * LINE.EDGE)
	else
		self.round = nil
		self:Edge(self.out or LINE.OFF)
	end
	self.shade = nil
	self:Shade()
end

-- Its name: the title face in full ink, on the layer over every outline, laid clear of the other names (Plate.Lay).
-- It is never bare on the world: on its piece's fade or card, else on a dark chip of its own (`back`).
function Overlay:Named()
	if self.plate or not Plate.order[self] then return end
	-- Sized and positioned on first Plate.Put; plate.back is created lazily only when placed off-center.
	local plate = CreateFrame("Frame", nil, Plate.layer)
	plate:Hide()
	plate.on = false
	plate.backed = false
	self.plate = plate
	self.label = UI.Words(plate, UI.TitleFont(Plate.SIZE), UI.colors.text, { world = true, wrap = false, justify = "CENTER" })
	self.label:SetPoint("CENTER")
	self.label:SetText(self.said)
	if self.state then self:Look(self.state, self.off) end
end

-- Four strips `wide` round `to`, starting `near` off its edge.
function Overlay.Ring(e, to, near, wide)
	local far = near + wide
	for i = 1, 4 do e[i]:ClearAllPoints() end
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

-- The line: standing `out` off what it is drawn round, a dark edge on both its sides.
function Overlay:Edge(out)
	local to = self.over or self.frame
	if self.out == out and self.round == to then return end
	self.out, self.round = out, to
	Overlay.Ring(self.lines, to, out, LINE.WIDE)
	if self.darks[1] then Overlay.Ring(self.darks, to, out - LINE.EDGE, LINE.WIDE + 2 * LINE.EDGE) end
end

-- Whether it is an empty place: nothing of the piece is drawn under it.
function Overlay:Empty()
	local state = self.state
	return state == "empty" or (state ~= "idle" and self.was == "empty")
end

-- What lies over a piece, under its name. One way for every piece: a dark fade over what it draws, lighter under the
-- mouse, off while it is picked so you see what you are sizing. An empty place has the look's face there, a card,
-- so it reads as a thing that goes here. self.shade: "card", or the fade's strength.
function Overlay:Shade()
	local face = self.face
	if not face then return end
	if self:Empty() then
		if self.shade == "card" then return end
		self.shade = "card"
		Theme.Paint(face, UI.colors.bg, LINE.FACE_A)
		return
	end
	local a = LINE.SHADE[self.state] or 0
	if self.shade == a then return end
	self.shade = a
	Theme.Paint(face, 0, 0, 0, a)
end

-- "idle": play is drawing it, or its example. "empty": it was asked for and has nothing to show. `off`: the piece
-- is switched off (a box's `switch`) or stands in for something that isn't there (`grey`): its line is grey.
-- Every state has the same line at full strength. They differ by what lies in it: the fade, a card, a wash, the light.
function Overlay:Look(state, off)
	local was = self.state
	local changed = was ~= state or self.off ~= off
	-- (The picked piece's frame is its line: Focus.)
	local bare = (state == "picked" and self.box ~= nil) or nil
	if self.bare ~= bare then
		self.bare = bare
		self:Parts()
	end
	if changed then
		Theme.Paint(self.fill, off and UI.colors.dim or Theme.Accent, LINE.FILL[state] or 0)
		for i = 1, 4 do
			Theme.Paint(self.lines[i], off and UI.colors.dim or UI.colors.hot)
		end
	end
	if state == "idle" or state == "empty" then self.was = state end
	self.state, self.off = state, off
	-- (An empty place has nothing to keep clear of: its line is its edge.)
	self:Edge(self:Empty() and 0 or LINE.OFF)
	self:Shade()
	Plate.Hold(self, state == "picked" and not self.hidden and self.box == nil)
	if changed and (self.grouped or self.segs or self.seam) then Plate.Paint(self) end
	if changed then Plate.Looked(self, was) end
end

-- Its parts as they should show: none while it is put away or aside, and no line while its piece is the picked one.
function Overlay:Parts()
	local on = not self.hidden and not self.aside
	local bare, rim = self.bare, self.rim
	for _, t in ipairs(self.parts) do t:SetShown(on and not (bare and rim[t])) end
	-- (In a group its line is the group's: Plate.Paint.)
	if self.grouped or self.segs or self.seam then Plate.Paint(self) end
end

-- An outline's state changed. A pick and a let-go touch that piece's name alone: its place is kept while it is
-- picked (Plate.Lay), so nobody else's name moves. Anything else is laid again.
function Plate.Looked(o, was)
	local state = o.state
	if not (o.laid and (state == "picked" or was == "picked")) then
		Plate.Dirty()
		return
	end
	Plate.Shown(o, o.way ~= nil and state ~= "picked" and not o.aside and not o.under)
	local hand = o.box ~= nil and (o.box == dragging or o.box == Plate.sizing)
	if Plate.chipOn == o and not hand then Plate.Chip(nil) end
	-- (A name with no room waits for the mouse.)
	if state == "hover" and not o.way then Plate.Chip(o, o.said) end
end

function Overlay:SetShown(on)
	on = on and true or false
	local was = self.hidden
	self.hidden = not on
	self:Parts()
	if was ~= not on then
		if not on then Plate.Hold(self, false) end
		if Plate.order[self] then Plate.Dirty() end
	end
end

-- Out of the way of a picked piece that lies under it: nothing of it is drawn, its name neither, until that one is
-- let go (Focus).
function Overlay:Aside(on)
	on = on or nil
	if self.aside == on then return end
	self.aside = on
	self:Parts()
	Plate.Shown(self, not on and not self.hidden and self.way ~= nil and self.state ~= "picked" and not self.under)
end

-- Its name's words.
function Overlay:Say(text)
	if self.said == text then return end
	self.said = text
	if self.label then
		self.label:SetText(text)
		self.plate.said = text
	end
	Plate.Dirty()
end

-- The outline round `region` instead of the frame it was made on (a piece whose panel is larger than
-- the frame Edit Mode highlights: ShyChat's window).
function Overlay:Fit(region)
	if self.over == region then return end
	self.over = region
	for _, t in ipairs({ self.fill, self.face }) do   -- (the card may not be made yet)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", region, "TOPLEFT")
		t:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
	end
	self:Edge(self.out or LINE.OFF)
	if Plate.held == self then Plate.Hold(self, true) end
	if Plate.order[self] then Plate.Dirty() end
end

-- A picked highlight's light: one, worn by an outline that is no piece's (the game's own highlight, dressed as
-- ours). A picked piece has its frame instead (Focus).
function Plate.Hold(o, on)
	local hold = Plate.hold
	if not on then
		if Plate.held == o and hold then
			Plate.held = nil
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
	local to, out = o.over or o.frame, (o.out or 0) + LINE.WIDE / 2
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

-- Whose outline wears the light: its box, true for a game highlight. Nil: nobody's.
function HUD.Holds()
	local o, hold = Plate.held, Plate.hold
	if not (o and hold and hold:IsShown()) then return nil end
	return o.box or true
end

-- A piece's whole window as its line runs round it, for what stands on that line (its handles): the region, and
-- how far off it the line's middle stands. The picked piece: its frame, whose edge is the line (0 off it). Any
-- other while Edit Mode shows it: its outline, which lies over the whole window.
function HUD.Extent(box)
	local f = Focus.frame
	if f and Focus.box == box and f:IsShown() then return f, 0 end
	local m = box.mover
	if m and m:IsShown() then return m, (m.overlay.out or 0) + LINE.WIDE / 2 end
	return Extent(box), 0
end

-- The piece picked in Edit Mode while its outline is up, and whether it may be moved and sized (it isn't locked).
-- Said on the bus as it changes: "SHY_HUD_PICKED" (box, was).
function HUD.Picked()
	local m = unlocked and selected and selected.mover
	if not (m and m:IsShown()) then return nil end
	return selected, not Held(selected)
end

-- A mover's look: picked or in hand, under the mouse, an empty place, or drawn by play.
function Look(box)
	local m = box.mover
	if not m then return end
	local held = box == selected or dragging == box
	m.overlay.was = m.drawn and "idle" or "empty"
	local state = held and "picked" or (m.over and "hover" or (m.drawn and "idle" or "empty"))
	-- (Its name is made by the lay that follows, as for every piece: Plate.Lay. A look makes nothing.)
	-- (What a tool says after its name: "as wide as Chat".)
	m.overlay:Say(box.says and (box.title .. "  \194\183  " .. box.says) or box.title)
	-- Over its neighbours under the mouse, and over everything while it is the one picked: the next click there
	-- finds it first (Mover's Next).
	if m.baseLevel then
		local level = held and math.max(LINE.PICKED, (m.top or 0) + 1) or (m.baseLevel + (m.over and RAISE or 0))
		if m.level ~= level then
			m.level = level
			Focus.Stand(m, nil, level)
		end
	end
	-- Switched off, or standing in for something that isn't there (`grey`): a grey line. No sentence stands on a
	-- piece: its panel says why (HUD.Hint).
	local switch = box.switch
	if box.greyFn and box.greyFn() then
		m.overlay:Look(state, true)
	elseif switch then
		m.overlay:Look(state, not switch.get())
	else
		m.overlay:Look(state)
	end
	if HUD.OnLook then HUD.OnLook(box) end
end

-- Why a piece's line is grey, in a few words for its panel: its own word (`grey`), or what it would do switched on
-- (its switch's `hint`). Nil: it isn't.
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
	-- One thing picked at a time, the game's or ours: beside Edit Mode, its own lets go as ours is picked (a piece
	-- of the game's picked lets go of ours: Editor.lua). Its call runs as the game's own out of a fight, and only
	-- there is it made: in a fight nothing of ours is moved.
	if box and was ~= box and alongside and not InCombatLockdown() then EditModeManagerFrame:ClearSelectedSystem() end
	-- (A pick keeps a piece up: let go, it follows its group again. A found piece is found no more. The samples
	-- follow the pick: the picked piece's, and those of the pieces it leads.)
	if was ~= box then
		if was then
			was.found = nil
			Show.Follow(was)
		end
		if box then Show.Follow(box) end
		if unlocked then Samples.Look() end
	end
	if was then Look(was) end
	if box then Look(box) end
	Bar.Readout()
	if was ~= box then
		-- (A panel or a menu is one piece's: another picked, or none, it closes. A pick opens nothing.)
		Focus.Shut(was)
		Focus.Pick(box)
		Measure.Lay()
		if HUD.OnSelect then HUD.OnSelect(box) end
		Shy:Fire("SHY_HUD_PICKED", box, was)
	end
end

-- Docked to `box`, or to what is docked to it: it goes where `box` goes. Returns how many steps up `box` is, else nil.
local function Rides(other, box)
	local up, n = other, 0
	while up and n < DEPTH do
		if not DockSide(up) then return nil end
		up, n = Host(up), n + 1
		if up == box then return n end
	end
	return nil
end

-- What rides on the box in hand, nearest first: taken once as the drag starts (driver.riders).
-- Pooled lists and comparator avoid per-drag table and closure allocations.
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

-- True while a piece the game guards rides on `box`, docked to it or to what is docked to it: in a fight it stays
-- where it is, whatever `box` does. `each(other)`: called for every such piece.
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

-- Chat and the damage meter at the side of the action bars are one band with them. They stand beside the bars' housing
-- in many layouts, docked to nothing. So the bars carried (or stepped by a key) dock each one standing a seam off
-- their housing, and it goes along. The bars brought to one that stands apart dock it as they are let go of. The
-- window docks to the bars, never the bars to the window: the game holds its bars still in a fight, and what they
-- hung from with them.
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

-- The housings that move with `box`, its own and those of the bars that ride on it: { root, l, b, w, h, x, y }, x and
-- y off its corner. Empty for anything but the first bar of a housing.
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

-- Each window that stands free and may dock to the bars: fn(window, l, b, w, h), by its border. Chat and the meter;
-- `all`: the ones of ours you have placed too (the quests). One in its home belongs to the layout.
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

-- Docks the window to `root` where it stands: level with the nearer of the housing's top and foot.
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

-- The windows a seam off the housings of `box` dock to them. Returns whether any did.
function Hand.Gather(box)
	local bodies = Hand.Bodies(box, Riders(box, Hand.riderTmp))
	if #bodies == 0 then return false end
	Hand.gatherAny = false
	Hand.EachWindow(Hand.GatherOne)
	return Hand.gatherAny
end
Hand.FLUSH = 1.5   -- (two borders this near a seam apart stand a seam apart: whole pixels round them)

-- The bars are let go of. Back where they were taken from, or home with a window that was home too: the window is as
-- it was, the layout's to place. `stays`: they were put back.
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

-- The windows apart from the bars as these are taken up, for Hand.Pair.
function Hand.Apart(box)
	local list = Hand.pairs
	for i = #list, 1, -1 do list[i] = nil end
	if #Hand.Bodies(box, driver.riders) == 0 then return end
	Hand.apartBox = box
	Hand.EachWindow(Hand.ApartOne, true)
	Hand.apartBox = nil
end

-- The box in hand moved: what lines up on it is told (SHY_HUD_DRAGGING), as it goes, not only once it is let go of.
-- What rides on it is seated again: each takes the best side it has room on there (DockSeat), and is told
-- (SHY_HUD_CARRIED) so it lays itself out for where it stands now. Only once the box has moved a unit since: a box
-- held still costs nothing.
-- (SeatRiders reads the box and the turn from Hand, so a step makes no closure. HUD.Glide takes it as it is.)
-- (Each hangs from the box or from one that does, so the engine carries it. Its side can only change by the screen's
-- edge: with room all round for the riders on either side, they were seated once and are only told. Hand.sat.)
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

-- Whether the box in hand stands far enough from the screen's edges for what rides on it to fit on any side of it.
-- reachX, reachY: the furthest the riders reach past the box, read as it is taken.
function Hand.Roomy(box)
	-- (Its size as it stands now: one that grows in hand, the deck's column, reaches farther.)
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
local function Ride(box, left, bottom, width, height)
	if not left then left, bottom, width, height = Rect(box) end
	if not left then return end
	if driver.rodeX and math.abs(driver.rodeX - left) < 1 and math.abs(driver.rodeY - bottom) < 1 then return end
	driver.rodeX, driver.rodeY = left, bottom
	Hand.rideL, Hand.rideB, Hand.rideW, Hand.rideH = left, bottom, width, height
	Shy:Fire("SHY_HUD_DRAGGING", box)
	-- (Pushed home past its skirt, or pulled back off it: the skirt turns over, gliding there, Hand.turning. One
	-- still gliding is left to its glide meanwhile: the engine carries it along with the box.)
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
-- Whether what rides on the piece in hand is turning over its side now: it may glide there (Glide.lua).
function HUD.Turning() return Hand.turning == true end

-- Whether `box` rides the box in hand (docked to it, or to what is): the engine moves it along. What hangs on
-- `box` may hang on it for the drag, as on a box in hand.
function HUD.Riding(box)
	local riders = dragging and driver.riders
	if not riders then return false end
	for i = 1, #riders do
		if riders[i] == box then return true end
	end
	return false
end

-- How far what is docked under `box` (and under that) reaches below its foot, seams and all, in UIParent units: the
-- room a window leaves itself above it (the quests, the menu under them).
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

-- A drag's mark (HUD.WasDragged) holds for the release that ended it, so that release clicks nothing. By the next
-- frame it is gone: a later click on the piece is a click, whatever it pressed.
local function Unmark()
	local box = driver.marked
	driver.marked, driver.unmarking = nil, nil
	if box then
		box.wasDragged = false
		Lead(box).wasDragged = false
	end
end

-- Shared drop settlement callback for StopDrag (avoids allocating a closure per drop).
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
		-- (Nothing in hand: nothing follows the mouse either, whatever was left running.)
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
	-- A plain free window drop with no docked children moves nothing else; skip Glide's full-screen snapshot.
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
	if Shy.Grid then
		Shy.Grid.Hide("drag")
		Shy.Grid.See(box.foreign or box, false)
	end
	if unlocked then Plate.Dirty() end
	if unlocked and selected and Focus.wanted and HUD.OnOpen then HUD.OnOpen(selected) end
	if Edge.due then Edge.Sweep() end
	Hand.Fresh()
end

-- A carry ends here, whatever goes wrong on the way. An error while the piece settles is told, and the piece is
-- let go all the same: nothing is left in hand, and nothing follows the mouse.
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
end
StopDrag = Shy.Clocked("hud: a piece let go", StopDrag)

-- A carry lasts while the left button is held. Its mouse-up can be lost (let go outside the game's window, behind
-- a loading screen), and the game's own word that a button went up with it. So whatever follows the mouse looks at
-- the button itself each frame: up, the carry ends. True when it ended.
function Hand.LetGo()
	if IsMouseButtonDown("LeftButton") then return false end
	StopDrag()
	return true
end

-- A fight begins with a guarded piece in hand, or with one riding along: once the fight locks it, it could not be
-- let go of and would follow the mouse until a reload. It is let go now, where it is. (Asked of the pieces
-- themselves: the lockdown begins only after the event that says the fight began.)
function Hand.Fight()
	local box = dragging
	if not box then return end
	local guarded = box.secure or (box.foreign or box):IsProtected()
	for _, rider in ipairs(driver.riders or {}) do
		guarded = guarded or rider.secure or (rider.foreign or rider):IsProtected()
	end
	if guarded then StopDrag() end
end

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
	-- (Shift held: it may go off the screen. Asked only as Shift changes.)
	local loose = IsShiftKeyDown()
	if loose ~= self.loose then
		self.loose = loose
		Hand.Shift(box, loose)
	end
	-- (Held by us, it is where the mouse would have it; moved by the engine, where the engine put it, which may
	-- keep it on the screen.)
	if Hand.loose then Hand.Rides(box) end
	Hand.at = nil
	local left, bottom, width, height
	if self.pinned then
		local ui = self.ui or UIParent:GetEffectiveScale()
		left, bottom, width, height = x / ui - self.grabX, y / ui - self.grabY, Hand.w, Hand.h
	else
		left, bottom, width, height = Rect(box)
	end
	-- (On a seat or a line, moved mostly one way: the other way is held.)
	local l, b = Hand.Rail(box, x, y, Snap(box, left, bottom, width, height))
	-- (A seat held a moment is tried, and one left is let go of, before the piece moves off it.)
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
	-- (Where it stands now, for whatever reads it in this step: worked out, not asked.)
	if standL and next(Hand.rides) then Hand.sl, Hand.sb, Hand.at = standL, standB, true end
	local at = box.landKept or {}
	box.landKept = at
	at[1], at[2] = l, b
	box.landAt = l and at or nil
	HUD.DragTurn(box)   -- (a window turns over its header the moment the room under it runs out)
	Ride(box, standL, standB, width, height)
	-- (What it would stand against, told as that changes: a piece laid out by it turns as you move it.)
	local side, level = HUD.Against(box)
	if side ~= box.leansOn or level ~= box.leansLevel then
		box.leansOn, box.leansLevel = side, level
		Shy:Fire("SHY_HUD_AGAINST", box, side, level)
	end
	if unlocked then Plate.Hand() end
	-- (Only for this step: before the next, the engine may have moved it.)
	Hand.at = nil
end)

-- Our own boxes are moved by the engine (StartMoving) while nothing is in reach (Guides): re-anchoring a frame
-- on every frame of a drag is said to draw its text a frame behind its art on this client. An adopted frame is
-- moved by re-anchoring, since it isn't set movable. Either starts from where the press began (cx, cy), so it
-- doesn't lag the cursor by the distance a press travels before it becomes a drag.
local function StartDrag(box, cx, cy)
	box = Lead(box)
	-- (Asked before anything is said: a drag that can't begin tells nobody it did.)
	if dragging or box.still or box.carried or Busy(box) or (Held(box) and not keeps) or not Rect(box) then return end
	dragging = box
	Hand.Fresh()
	-- (Taken up on its way somewhere: its glide ends, and the mouse holds it by the point pressed, where it was drawn.)
	local sx, sy
	if HUD.GlideStop then sx, sy = HUD.GlideStop(box) end
	if sx then
		if not cx then cx, cy = GetCursorPosition() end
		local ui = UIParent:GetEffectiveScale()
		cx, cy = cx - sx * ui, cy - sy * ui
	end
	-- Where it was taken from: its seat beside a host, or its home.
	if DockSide(box) and box.dockedOn then
		local seatBuf = box.leftSeatBuf or {}
		box.leftSeatBuf = seatBuf
		seatBuf[1], seatBuf[2] = box.dockedOn, box.dockedBy or Host(box)
		box.leftSeat = seatBuf
	else
		box.leftSeat = nil
	end
	box.wasSeated = box.leftSeat ~= nil   -- (pulled off, its name says it is free)
	Hand.oHost = box.leftSeat and box.leftSeat[2] or false
	Hand.oSide = box.leftSeat and box.leftSeat[1] or false
	-- (Where it stood, as wide as it stood: brought back there, its seat opens again that size, Hand.Intent.)
	Hand.wl, Hand.wb, Hand.ww, Hand.wh = Rect(box)
	Hand.wHost, Hand.wSide, Hand.wIns, Hand.wKind, Hand.cancel = false, false, false, false, false
	-- (A bar as wide as the piece it stood on: its own width again, before anything of it is measured. The seat it
	-- left closes up, gliding, before the carry reads where the other pieces stand.)
	seq.Lift(box, cx)
	if box.leftSeat then Hand.Glide(Hand.Close) end
	-- (Escape puts it back where it was taken from: the keys are heard for the carry, out of a fight.)
	if not HUD.keys:IsShown() and not InCombatLockdown() then
		Hand.keyed = true
		HUD.keys:Show()
	end
	-- (Where it stood in its seat: let go within a seam of there, it stays as it was, seat and all.)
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
	-- (Where it is taken from, read before it moves: the first step may snap it already.)
	driver.rodeX, driver.rodeY = Rect(box)
	HUD.Hush()
	Shy:Fire("SHY_HUD_MOVING", box)
	-- (Whoever heard that let go of it: nothing more is done for a carry that is over.)
	if dragging ~= box then return end
	Look(box)
	Plate.Dirty()
	-- What it leads hangs from it where it stands, so the engine moves them as one. (Before it moves: hung after,
	-- each would ride off its head by what the mouse travelled since the press.)
	local bl, bb = Rect(box)
	for _, other in ipairs(boxes) do
		local ol, ob = Rect(other)
		if other.leader and Lead(other) == box and not Focus.Within(other, box) and bl and ol then
			local s = Scaled(other)
			HUD.Attach(other, box, "BOTTOMLEFT", "BOTTOMLEFT", (ol - bl) / s, (ob - bb) / s)
		end
	end
	-- What it lines up with, where each stands now, and what moves with it: read once for the drag.
	Hand.Take(box, true)
	Hand.Apart(box)
	driver.turned = Hand.pushed or false   -- (the skirt's side as it is taken up: Ride glides it when that changes)
	-- (Over every other piece for the carry, with what hangs from it; under open windows.)
	if Shy.Layers then Shy.Layers.Carry(box, driver.riders) end
	if not box.foreign then Hand.Rides(box) end
	-- (What rides on it stops gliding: the hand moves it now.)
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
			-- (Taken in hand was said: so is its end, where it stands.)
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
			-- (No longer the piece in hand: this stops following.)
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
			if unlocked then Plate.Hand() end
		end)
	else
		-- Docked, it hangs from its host: it stands on the screen by itself for the drag. And it starts from where the
		-- press began (the engine would start from where the mouse is now): the point you took it by stays under the mouse.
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
	-- This client sometimes never delivers the mouse-up to a dragged frame.
	driver:RegisterEvent("GLOBAL_MOUSE_UP")
	-- (Last: the box is already moving.)
	if Shy.Grid then
		Shy.Grid.Show("drag")
		Shy.Grid.See(box.foreign or box, true)
	end
end
StartDrag = Shy.Clocked("hud: a piece taken in hand", StartDrag)
driver:SetScript("OnEvent", StopDrag)

-- A game window an addon moves itself (no piece of the screen) lines up as a dragged piece does. It
-- stands in for itself with a proxy, as an adopted frame does: nothing is written onto the window.
local strays = {}   -- game window -> its stand-in

function HUD.Guide(frame)
	local box = strays[frame]
	if not box then
		-- (One forwarder a method, kept: this is asked on every frame of a drag.)
		-- (It lines up only: a game window no piece holds docks to nothing.)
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

-- A handle sizing an edge to a line (Grip.lua): the guide lit there, as for a move. nil puts one away.
-- The lines a resized box's moving edges snap to, as a dragged box's do: a seam in from the screen's edges, its middle,
-- and the other pieces' edges, on them or a seam off them. Taken once as the resize starts (nothing else moves while
-- it goes on): { x = { { at, guide, soft }, ... }, y = { ... } }, in UIParent units. soft: the screen's middle, no edge
-- of anything.
-- (Docked to `box`, or to what is docked to it: it moves as `box` is sized, so its edges are no lines to size by. Only
-- its sides stay, when it hangs level with an edge the drag keeps still (`holds`): the map's edges meet the quests'.)

-- In `box`'s column or row and level with an edge the drag keeps still (`holds`: the corner it keeps, HUD.Hold): its
-- sides along that edge stay put as `box` grows. Docked to it, or to what is, or at its home there (the quests and the
-- menu under the map, the deck: read off where each stands). Returns the axis they line up on ("x" under or over it),
-- else nil. A piece you placed free is a line as any piece is: not this.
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

-- `sized`: the box is sized where it stands, not moved. A seam off another piece's side is a line only where the two
-- stand side by side (level with it across, or over and under it up): over chat, the meter's side meets chat's on it
-- alone, not on a second line a seam past it.
-- Optional `out` scratch table pools snap-line records across drags (zero repeat allocation);
-- callers without `out` receive fresh un-aliased tables safe to retain across calls.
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
-- The nearest of `lines` (EdgeLines' x or y) within a drag's reach of `v`: where the edge goes, and its guide. Nil
-- with none near. `firm`: real edges only, not the screen's middle.
-- The reach is the hand's, as a carry's is (Hand.Pace). A strong line (its fourth: the borders it can meet, a twin's)
-- reaches farther (Hand.Strong) and comes before any other in reach, as a seat comes before the lines; then a twin's
-- size (the fourth a number: its reach). `held`: where the edge landed a step ago. That line reaches farther and
-- counts nearer, so the edge doesn't flicker between two.
-- `left`: where the edge stood as it was taken. A line there holds it by a seam only, so a small change comes at once.
-- Brought back there, no line farther than a seam takes it: the piece gets the size it had.
-- `side`: which edge of the piece moves. A line for another one (its sixth) is none for it.
-- Returns the border it meets too (its fifth: the side, then the rect of the piece), to be lit.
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

-- meets: the border a sized edge lands against, lit along its length as a seat's is.
function HUD.ShowGuides(x, y, meets)
	guides.At(x, y)
	if meets then guides.Join(meets[1], meets[2], meets[3], meets[4], meets[5]) else guides.Join(nil) end
end

-- Keeps the box's center in place.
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

-- Where the box would stand at that scale (SetScale: its center kept), as an outline, for a size being picked
-- that the box takes only once it is let go of; no scale puts the outline away.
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

-- The bare scale: nothing moved and nothing kept (a corner drag sets it many times before it lets go). `quiet`: a
-- step of that drag, told nobody (whatever fits itself to whole pixels walks every region it has): the drag says
-- SHY_HUD_SCALED once, as it lets go.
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

-- A width and height the player gave a game frame (HUD.Sized): back to the game's own.
local function ResetSize(box)
	local saved = Saved(box)
	if not saved or not saved.w or Busy(box) then return end
	saved.w, saved.h = nil, nil
	Tidy(box)
	HUD.Apply(box)
	Told.Moved(box)
end

-- Back to the size it had before layout mode gave it one; the center stays.
local function ResetScale(box)
	ResetSize(box)
	local saved = Saved(box)
	if not saved or not saved.scale then return end
	-- (Back to the scale it starts at: ours at the one its addon gave it, as HUD.Apply wears it.)
	SetScale(box, box.foreign and (box.homeScale or 1) or box.givenScale or 1)
	saved.scale, box.scaled = nil, nil
	Tidy(box)
end

-- A step by the arrow keys. A piece stuck to another's side slides along that side and stays on it; stepped off
-- the side, it comes away.
local function Nudge(box, dx, dy)
	if Busy(box) or Held(box) then return end
	-- (A piece that moves itself takes the step as it takes a carry.)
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

-- A piece you stuck to another, as numbers: the piece it holds to, the side of that piece it stands on, the edge it
-- is level with there ("TOP" or "BOTTOM" beside it, "LEFT" or "RIGHT" over or under it) and how far along the side it
-- stands off that edge, in units (up and to the right are more). nil: stuck to nothing, or seated by its host.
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

-- That offset, typed: it slides along the side to there and stays stuck. `level`: the edge to measure from (as it
-- is where not said). One step to undo. False where it is stuck to nothing, in a fight for what a fight guards, or
-- locked.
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

-- To the middle of the screen, across (true) or up and down.
local function Center(box, across)
	if Busy(box) then return end
	local left, bottom, width, height = Rect(box)
	if not left then return end
	if across then left = UIParent:GetWidth() / 2 - width / 2 else bottom = UIParent:GetHeight() / 2 - height / 2 end
	Place(box, left, bottom)
	Remember(box)
end

-- Managing a box: its menu, and pressing it

local SIZES = { 0.6, 0.8, 0.9, 1, 1.1, 1.25, 1.5 }

-- A piece that moves itself (box.carryFn): told each frame how far the mouse went from the press, UIParent units,
-- and where the press was; told once more as it is let go (done). Nothing of the screen's lines or seats is asked.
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

-- A press on a box became a drag (UI.Pull decides, as for everything that is clicked and dragged): it is carried.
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

-- A piece taken in hand from code, the mouse already down and moving on something of its own (a tab pulled off its
-- row): it is in hand at once, by the spot under the mouse now, and keeps to the mouse. It lines up with the screen
-- and the other pieces only as it is let go. False when it can't be taken (another is in hand). The screen's lock
-- isn't asked: what takes it up asks HUD.Holding() itself (a chat tab may come out with the screen locked).
-- `byX`, `byY`: the spot of it to bring under the mouse and keep there, where that is not under it now (the screen's
-- pixels, as the cursor's): a tab pulled off its row was pressed there. Nothing is saved of it until it is let go.
-- `lines`: a function asked at each step of the carry. While it says true the piece lines up and takes seats in hand,
-- as one carried the ordinary way; while it says false it keeps to the mouse, and so it is let go (a chat window
-- over a row it may join).
function HUD.TakeUp(box, byX, byY, lines)
	if dragging or pending then return false end
	-- (Where it stands can't be read: asked first, so nothing is told of a carry that never was.)
	if not Rect(Lead(box)) then return false end
	-- (A piece that moves itself may hand its drag to another: its own ends here.)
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
	StartDrag(box, x, y)   -- (it listens for the mouse let go itself, once the piece is in hand)
	if not dragging then
		-- Not taken after all (where it stands can't be read): nothing is left waiting on the mouse.
		keeps = false
		StopDrag()
	end
	return dragging ~= nil
end

local function Press(box)
	-- (Pressed on its way somewhere: how far it is from its place is noted, so the point pressed is the one held.)
	if HUD.GlidePress then HUD.GlidePress(Lead(box)) end
	local x, y = GetCursorPosition()
	-- (One press at a time: its table is used again.)
	local p = driver.press or {}
	driver.press = p
	p.box, p.x, p.y = box, x, y
	pending = p
	Shy.UI.Pull.Down(box)
	driver:RegisterEvent("GLOBAL_MOUSE_UP")   -- see StartDrag
	-- (The grid, if it isn't made yet, starts on its turns while the press may still become a carry.)
	if Shy.Grid and Shy.Grid.Warm then Shy.Grid.Warm() end
end

-- The box's menu: its title, the entries the frame's owner writes (`extra`) and the box's own (`more`), then two
-- tools for the whole screen. Tools are square buttons in the menu's foot strip, not rows (entry:SetTool), so no
-- piece's menu spends rows on them: the screen's lock (the one lock, as its padlock by the minimap), and Edit
-- Mode, ours, where the piece's place, size, centring and resets are. With Edit Mode open there is no tool for it.
-- A writer that starts with a title of its own (the row that was clicked) makes that the header, and the box's
-- title is written in the foot strip instead.
--
-- The rows every piece gets, written here once and in this order, under the rows its own writers gave:
--   its own settings         the checkboxes and choices its addon told the Settings room for this piece (an entry
--                            marked `piece = id`), each as a checkbox or a row with its value and a flyout of radios
--   When it shows            the rule it wears (Shy.Visible), as a row with its value and a flyout
--   Reset place and size     while the piece is not where and as it starts (HUD.IsChanged); asked twice
--   Turn it off              a piece with a switch (box.switch), out of Edit Mode; asked twice, taken back by a
--                            click on the notice it leaves (HUD.TurnOff)
-- and the tools: Settings (the Settings room at this piece's addon), the screen's lock, Edit Mode.
-- A row that does nothing for a piece is left out. One a writer already wrote under the same words is not
-- written twice. `toolsOnly`: the menu is a row's inside the piece, so only the Settings tool is written. Sliders and the game's own Edit Mode settings stay in Edit Mode's panel.
-- A piece switched off from its own menu. It is gone from the screen, so the way back is said where it can be
-- seen: a notice that stands for a while and turns it on again at a click, and a line in chat that stays.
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
HUD.OFF_HOLD = 30   -- seconds the notice of a piece switched off stands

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
	-- A row that can't be used now is greyed and its hover says why.
	local function Able(entry, each)
		local on, why = each.enabled()
		if on ~= false then return true end
		entry:SetEnabled(false)
		if type(why) == "string" then entry:SetTooltip(why) end
		return false
	end
	-- A choice: the row shows what is picked, and its flyout lists the choices. `only`: a value offered only
	-- while it is the one picked. A choice that can't be changed now has no flyout, so its hover can say why.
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
	-- (Its own rule is ticked together in the Settings room: offered here only while it is the one in use.)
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
	-- Its switch. A menu opens only on a piece that is on, so this is one way: it asks twice, and what it did can
	-- be taken back at once (HUD.TurnOff). In Edit Mode the panel's On box is the switch, both ways.
	local switch = box.switch
	if switch and not unlocked and switch.get() == true then
		local off = root:CreateButton("Turn it off", function() HUD.TurnOff(box) end)
		off:SetDanger()
		off:SetConfirm("Turn it off?")
		off:SetTooltip("You can turn it back on in Edit Mode: find it there by its name.")
	end
	Tools()
end

-- `row`: the row inside the piece that was clicked. The menu hangs from it (UI.ContextMenu's opts.row). Without
-- one (a click on the piece's background) it opens at the cursor.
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
		-- A menu of a row inside the piece (hung from the row, or headed by a title of the row's own) is about
		-- that row: the piece's rows are left to the piece's own menu, and only its tools are here.
		local titles = 0
		for _, item in ipairs(root.list) do
			if item.heading and not item.section then titles = titles + 1 end
		end
		HUD.PieceRows(root, box, row ~= nil or titles > 1)
		HUD.ScreenTools(root)
	end, opts)
end

-- The two tools for the whole screen, the same in every menu that has them (a piece's, the family's own): the
-- screen's lock, ticked while it is locked, and Edit Mode. With Edit Mode open there is no tool for it.
-- `before`: runs before Edit Mode opens (a menu that first puts something of its own away, as the game menu's does).
function HUD.ScreenTools(root, before)
	root:CreateCheckbox("Lock the screen", function() return HUD.Locked() end, function() HUD.SetLocked(not HUD.Locked()) end)
		:SetTool("lock")
	if unlocked then return end
	root:CreateButton("Edit Mode", function()
		if before then before() end
		HUD.SetUnlocked(true)
	end):SetTool("window")
end

-- Boxes

function MoverShown(box)
	if not unlocked or HUD.bare or box.ownDrag or box.still or box.carried or box.leader or box.retired or not Active(box) then return false end
	if box.awayFn ~= nil and box.awayFn() == true then return false end
	if Show.Off(box) then return false end
	-- (Looking for a piece by name: the others' movers are out of the way, but the one you picked.)
	if HUD.Sifted and box ~= selected and HUD.Sifted(box) then return false end
	local frame = box.foreign
	-- One of ours: its outline is up while the piece is traced (HUD.Update: play draws it, or it was asked for).
	if not frame then return box.traced == true end
	local seen = Visible(frame)
	-- Edit Mode shows its own frames; a ghost it leaves out (its own setting for that frame off) keeps ours.
	if alongside and box.editMode and not (box.ghost == true and not seen) then return false end
	if Rect(box) == nil then return false end
	if seen then
		-- Not over a frame faded out of sight (ShyDock's swing row stands in for the game's swing bars).
		local alpha = frame:GetEffectiveAlpha()
		return not issecretvalue(alpha) and alpha >= 0.05
	end
	-- Away just now: its place shows only when asked for (Show.Asked), and only if it has one to show (`ghost`:
	-- true, or a function that is asked).
	if not Show.Asked(box) then return false end
	local ghost = box.ghost
	if type(ghost) == "function" then return ghost(box) == true end
	return ghost == true
end

-- A mover lies over its box in layout mode, Shy's own over the game's where they overlap. An adopted
-- frame's is a child of UIParent laid over it, not a child of Blizzard's frame (bars lay out their
-- children), and stands in the frame's strata when that is higher.
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

-- Pieces on top of each other: the one a click would pick is the one that lights, and a click on the one already
-- picked goes to the next one down under the mouse (the last gives way to the first). The wheel is the game's: it
-- zooms.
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
	for i, other in ipairs(stack) do
		if other == box then return stack[i % #stack + 1] end
	end
end

-- A click on the piece picked already goes to the piece under it, once the moment for a second click has passed
-- (two make a double click, which opens the piece's panel). Nil: it is called off.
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

-- What a right click opens for a piece is one thing, and one piece's: its panel, or a menu. This is its one owner.
-- Asked for (Settings on the name tab, a double click, a right click on the piece or a handle), the picked piece's
-- panel opens. It closes as another piece is picked or none, and when asked to (the panel's own close, Esc, a click
-- on the rail). A pick alone opens nothing. Said on the bus as it changes: "SHY_HUD_PANEL" (on, box).
--   Shy.HUD.OnShut()   the panel closes, its piece still picked (PiecePanel.lua)
function Focus.Shut(box)
	UI.CloseMenu()
	if not Focus.wanted then return end
	Focus.wanted = false
	if HUD.OnShut then
		HUD.OnShut()
	elseif HUD.OnSelect then
		-- (Told of no pick, the panel closes; then of the pick again, which opens nothing.)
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
-- The piece whose panel is asked for. Nil: none is.
function HUD.PanelWanted()
	return Focus.wanted and selected or nil
end

local function Mover(box)
	local m
	if box.foreign then
		m = CreateFrame("Frame", nil, UIParent)
		m:SetAllPoints(box.foreign)
		local strata = box.foreign:GetFrameStrata()
		-- A ghost stands within another piece (its mover under ours otherwise): over it, so it can be taken out.
		Focus.Stand(m, (STRATA[strata] or 0) > STRATA.HIGH and strata or "HIGH", box.ghost == true and 120 or 50)
	else
		m = CreateFrame("Frame", nil, box)
		m:SetAllPoints()
		-- (A layer of its own, whatever its piece's: a picked piece is raised under it. Focus.)
		Focus.Stand(m, "HIGH", 100)
	end
	-- (ownStrata, ownBase: where it stands over its own piece alone, before Focus.Nest. 0: not stood yet. at: its
	-- left, bottom, width, height and area as Focus.Nest last read them; atState 0: to be read, 1: read, 2: couldn't
	-- be read. strata: the one Focus.Settle stood it in, false till then. Its seat in Nest's list is made now too:
	-- a look makes nothing.)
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
		-- (Another button pressed while a piece is pressed or in hand: letting it go opens nothing.)
		self.pressedOver = button ~= "LeftButton" and (dragging ~= nil or pending ~= nil)
		if button ~= "LeftButton" then return end
		-- (A click another tool is waiting for: the piece to match.)
		if HUD.OnPress and HUD.OnPress(box) then return end
		-- A click picks, a drag moves. `again`: the click before picked this one too. `twice`: and it was a moment ago.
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
			-- (A press that moved was a move of the picked piece: the pick stays.)
			if self.moved then
				Plate.clicked, Focus.clicked = nil, nil
				return
			end
			-- The click ended where it began: the piece is picked, and nothing opens. Twice in a moment, its panel opens.
			-- Once, on the one picked already, it goes to the piece under it (Focus.Wait).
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

-- A game frame away just now may be kept too small to take hold of (a row with nothing in it): its outline is no
-- smaller than GHOST_LEAST each way, about the frame's middle, until the frame is back.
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

-- A mover lies over its piece's whole window (Extent), wherever that is just now: a housing comes and goes.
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
-- The picked piece, over the rest
---------------------------------------------------------------------------
-- The picked piece stands over every other piece on a solid ground: the look's face at full strength behind its
-- whole window, so nothing under it shows while you work on it. Its fade is off; its line and handles are over it.
--   A piece of ours is raised as one: its box, so what it draws and its example come with it, and its window where
--   that is a frame of its own. Each goes back to the strata and level it had as the piece is let go, as another is
--   picked, as Edit Mode closes and as a fight starts.
--   A game frame is never restacked. The ground goes right under it where it stands. Another piece that crosses it
--   steps aside until it is let go: its outline and name go, and one of ours that would draw over it shows nothing.
-- Picking another touches those two pieces. One ground, used again.

-- Whether `frame` hangs from `from`, however far down.
function Focus.Within(frame, from)
	local n = 0
	while frame and n < DEPTH do
		if frame == from then return true end
		frame, n = frame:GetParent(), n + 1
	end
	return false
end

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

-- Right under a game frame, where it stands. Under its housing too, where an addon draws one behind it: the piece
-- keeps its own panel on the ground.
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

-- What crosses a picked game frame steps aside. `fs`, `fl`: the frame's strata and level.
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

-- Everything back as it was.
function Focus.Back()
	local fight = InCombatLockdown()
	for i = Focus.n, 1, -1 do
		local e = Focus.raised[i]
		if fight and e.frame:IsProtected() then
			-- (It can't be restacked in a fight: as the fight ends.)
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
		-- (Only if the piece left it there: one that fades itself has its own back already.)
		if e.alpha and other:GetAlpha() == 0 then other:SetAlpha(e.alpha) end
		e.box, e.alpha = nil, nil
	end
	Focus.asides = 0
end

-- The highest frame among `...` and all that hangs from them, by strata then level. `skip`: the piece's outline,
-- left out with all under it. `grips`: its handles, which stand over the outline by their own rule. `game`: the walk
-- is in a game frame's tree, where a frame may be forbidden. (An addon can't parent a forbidden frame, so none hangs
-- from a frame of ours.)
function Focus.Top(skip, grips, game, s, l, ...)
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
		if own and not (game and f:IsForbidden()) then
			local fs, fl = STRATA[f:GetFrameStrata()] or 0, f:GetFrameLevel()
			if fs > s or (fs == s and fl > l) then s, l = fs, fl end
			s, l = Focus.Top(skip, grips, game, s, l, f:GetChildren())
		end
	end
	return s, l
end

-- Returns the strata and level an outline needs to stand over every bigger outline it overlaps.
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

-- An outline's place in UIParent units into its at fields (Rect's, in one ask). ui: the screen's scale. False when
-- it can't be read.
function Focus.Read(m, ui)
	local l, b, w, h = m:GetRect()
	m.atState = 2
	if l == nil or b == nil or w == nil or h == nil then return false end
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return false end
	local s = m:GetEffectiveScale() / ui
	m.atL, m.atB, m.atW, m.atH, m.atArea, m.atState = l * s, b * s, w * s, h * s, w * h * s * s, 1
	return true
end

-- Outline m's strata and base, raised over outline o if o is bigger and they overlap by more than a touch. Both
-- read (Focus.Read).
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

-- Every shown outline over the bigger outlines it overlaps, from its own place (Focus.Over). Biggest first, so each
-- one it must clear is already stood. fresh: every outline's place read again; else only those stood since the
-- last read (Focus.Over: their pieces said they changed), the others' kept. (Its list has a seat for every outline,
-- made with it; the seats past those shown hold false.)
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
				-- (Its place can't be read: over its own piece, nested in nothing.)
				Focus.Settle(box, m.ownStrata, m.ownBase)
			end
		end
	end
	for i = n + 1, #list do list[i] = false end
	table.sort(list, Focus.Bigger)
	for i = 1, n do
		local box = list[i]
		-- (The picked piece keeps where it stands: Focus.Over.)
		if box ~= picked then
			local m = box.mover
			local strata, base = m.ownStrata, m.ownBase
			for j = 1, i - 1 do strata, base = Focus.Clear(m, list[j].mover, strata, base) end
			Focus.Settle(box, strata, base)
		end
	end
end

-- The outline at this strata (its index in ORDER) and base level. True where it was stood anew.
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

-- A piece's outline over everything the piece draws: its box, its window and all that hangs from them, whatever
-- strata and level those have in play. The fade, the line and the press are the outline's, so no cell or button of
-- the piece shows over its fade or takes the mouse from it. True where the outline was stood anew. later: part of a
-- pass over many outlines, whose Focus.Nest stands it once they are all placed.
function Focus.Over(box, later)
	local m = box.mover
	if not m or InCombatLockdown() then return false end
	local g = HUD.Grip and HUD.Grip(box)
	local grips = g and g.all
	local root, game = box.foreign or box, box.foreign ~= nil
	local s, l = Focus.Top(m, grips, game, 0, 0, root)
	local e = Extent(box)
	if e ~= root and e.GetChildren and not Focus.Within(e, root) then s, l = Focus.Top(m, grips, game, s, l, e) end
	local house = box.foreign and HUD.HousingOf(box.foreign)
	if house and house ~= e and house.GetChildren then s, l = Focus.Top(m, grips, false, s, l, house) end
	-- (Raised for the pick, what it draws stands in the outline's strata: the outline goes over it there.)
	if Focus.n > 0 and Focus.box == box then
		local top = s == (STRATA[m:GetFrameStrata()] or 0) and l or 0
		if m.top == top then return false end
		m.top = top
		Look(box)   -- (its name is its tab's, stood by the pick: Focus.Pick)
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

-- The frame's ground: the look's window face, a little of the world showing through.
function Focus.Face()
	local c = UI.colors.hud
	return c[1], c[2], c[3], UI.GROUND.focus
end
-- (The look's thin border, its small make, with the focus colour on its edge; its face the ground.)
Focus.DRESS = { mini = true, looks = true, brackets = false, line = false, fill = Focus.Face, border = UI.colors.hot }
-- (The tab's ground is the look's own, whole: its name reads at any Background.)
function Focus.TabFace()
	local c = UI.colors.hud
	return c[1], c[2], c[3], 1
end
Focus.TAB_DRESS = { mini = true, looks = true, brackets = false, line = false, fill = Focus.TabFace, border = UI.colors.hot }
Focus.rect, Focus.tabRect = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }

-- A press on the tab is a press on the piece.
function Focus.Pass(script)
	return function(_, button)
		local m = Focus.box and Focus.box.mover
		if m then m:GetScript(script)(m, button) end
	end
end

function Focus.Build()
	local f = CreateFrame("Frame", nil, UIParent)
	Focus.frame = f
	f:Hide()
	UI.Panel(f, Focus.DRESS)
	-- (The look's face and what lies behind it go on a frame that never shows: only the edge is drawn.)
	f.away = CreateFrame("Frame", nil, f)
	f.away:Hide()
	if f.shyLook then UI.LookFace(f.shyLook, f.away, f.away) end
	local T = Focus.TAB
	local tab = CreateFrame("Frame", nil, f)
	f.tab = tab
	tab:SetHeight(T.tall)
	UI.Panel(tab, Focus.TAB_DRESS)
	tab:EnableMouse(true)
	tab:SetScript("OnMouseDown", Focus.Pass("OnMouseDown"))
	tab:SetScript("OnMouseUp", Focus.Pass("OnMouseUp"))
	tab.name = UI.Text(tab, "", Plate.SIZE, true, UI.colors.head)
	tab.name:SetWordWrap(false)
	tab.name:SetPoint("LEFT", T.pad, 0)
	tab.settings = UI.Button(tab, "Settings", 80, function() HUD.WantPanel(true) end)
	local wide = tab.settings.text and tab.settings.text:GetStringWidth()
	if not wide or issecretvalue(wide) then wide = 60 end
	tab.settings:SetSize(math.ceil(wide) + 2 * T.pad, T.button)
	tab.settings:SetPoint("LEFT", tab.name, "RIGHT", T.gap, 0)
	tab.more = UI.Text(tab, "", T.more, false, UI.colors.dim)
	tab.more:SetWordWrap(false)
	tab.more:SetPoint("LEFT", tab.settings, "RIGHT", T.gap, 0)
	return f
end

-- The tab's words: the piece's name, and beside it where it stands or how big it is while it is moved or sized.
function Focus.Say(name, more)
	local tab = Focus.frame.tab
	if tab.said == name and tab.also == more and tab.wide then return end
	local T = Focus.TAB
	if tab.said ~= name or not tab.wide then
		tab.name:SetText(name or "")
		local wide = tab.name:GetStringWidth()
		if not wide or issecretvalue(wide) then wide = 40 end
		-- (As wide as its words, so the button beside it stands where the tab says it does.)
		tab.name:SetWidth(math.ceil(wide))
		tab.named = T.pad + math.ceil(wide) + T.gap + tab.settings:GetWidth() + T.pad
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

-- The frame round the picked piece: its window and MARGIN more on every side, on whole pixels. It hangs from the
-- piece's outline, so the engine moves and sizes the two as one; only what changed is set here. The tab stands on
-- its top edge, outside: inside where there is no room above, and never off the screen.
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
	local r = Focus.rect
	r[1], r[2], r[3], r[4] = L, B, R - L, T - B
	-- The tab shares no pixel with a handle: it stands off the border by more than a handle reaches, clear of the
	-- corner's square both ways. With no room above, inside if it fits between the corners, else under the piece.
	local tab, TB = f.tab, Focus.TAB
	local tall, wide = TB.tall, tab.wide or 0
	local sw, sh
	if Hand.held then sw, sh = Hand.sw, Hand.sh else sw, sh = UIParent:GetWidth(), UIParent:GetHeight() end
	local band, corner = TB.band, TB.corner
	if HUD.GripReach then band, corner = HUD.GripReach() end
	-- (The handles' reach is in screen pixels.)
	local off = UI.Px(math.max(band, corner / 2) / per + TB.clear, per)
	-- Above, else below, else beside its top corner, where it covers no other piece; else inside its own frame.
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
Focus.FINE = 1 / 64

-- Whether the frame or its tab lies over that rect: a name there is hidden for the pick, never cut.
function Focus.Covers(x, y, w, h)
	local f = Focus.frame
	if not (Focus.box and f and f:IsShown()) then return false end
	local r = Focus.rect
	if x < r[1] + r[3] and r[1] < x + w and y < r[2] + r[4] and r[2] < y + h then return true end
	r = Focus.tabRect
	return x < r[1] + r[3] and r[1] < x + w and y < r[2] + r[4] and r[2] < y + h
end

-- The piece that stands over the rest now: `box`, or nobody. Only while its outline is up.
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
	-- (The outline over all the piece draws where it stands now; the tab over the outline, under the handles.)
	Focus.Over(box)
	local tab = f.tab
	local ts, tl = m:GetFrameStrata(), m:GetFrameLevel() + Focus.TAB.rise
	if tab.strata ~= ts or tab.level ~= tl then
		tab.strata, tab.level = ts, tl
		Focus.Stand(tab, ts, tl)
		-- (Its button over the handles too: nothing takes a press meant for it.)
		Focus.Stand(tab.settings, ts, m:GetFrameLevel() + Focus.TAB.over)
	end
	f:Show()
	Focus.Say(m.overlay.said, nil)
	Focus.Lay()
	Plate.Under()
end

-- A mover came or went: the picked piece's frame follows its outline (the screen shown bare, a piece put away).
function Focus.Seen(box)
	if box == selected or box == Focus.box then Focus.Pick(selected) end
end

-- The piece that stands over the rest, its frame, how many frames were raised for it and how many pieces stepped
-- aside. Nil: nobody does.
function HUD.Focused()
	local f = Focus.frame
	if not (Focus.box and f and f:IsShown()) then return nil end
	return Focus.box, f, Focus.n, Focus.asides
end

-- That frame's rect on the screen (left, bottom, width, height: whole pixels) and how far it stands past the
-- piece's window on every side.
function HUD.FocusRect()
	if not HUD.Focused() then return nil end
	Focus.Lay()
	local r = Focus.rect
	return r[1], r[2], r[3], r[4], Focus.MARGIN
end

-- Its name tab as it stands: { words, more (what it says beside the name), where ("above", or with no room there
-- "inside" or "below"), inside (where == "inside"), left, bottom, width, tall, settings (its button), button (the
-- button's left, bottom, width and height), frame }. Nil: nothing is picked.
function HUD.Tab()
	if not HUD.Focused() then return nil end
	Focus.Lay()
	local tab, r, T = Focus.frame.tab, Focus.tabRect, Focus.TAB
	local wide = tab.settings:GetWidth()
	return { words = tab.said, more = tab.also, where = tab.where, inside = tab.inside, left = r[1], bottom = r[2], width = r[3], tall = r[4],
		settings = tab.settings, frame = tab,
		button = { r[1] + tab.named - T.pad - wide, r[2] + (T.tall - T.button) / 2, wide, T.button } }
end

-- The thin border the frame wears in the look worn: how thick it is on the left, top, right and bottom, in units,
-- and the colour on its edge. What stands on the border (the handles) matches these.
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

-- While Edit Mode is open a piece is looked at again when something says it changed (the look, below). TURN: the
-- milliseconds a look takes at most, a piece with a deep tree of frames being a long walk. SLOW: the seconds between
-- two looks at what changes with no word said (watch.Slow).
local watch = CreateFrame("Frame")
watch:Hide()
watch.TURN, watch.SLOW = 3, 1
watch.due, watch.dueSet, watch.head, watch.tail = {}, {}, 1, 0

-- One piece's outline as it should stand now: it sets only what changed. Returns whether anything did, and whether
-- the outline was up and stays up.
function Show.Mover(box)
	local m = box.mover
	if not m then return false, false end
	-- (One that can stand empty: a target taken or lost while you arrange.)
	if box.emptyFn and not box.foreign then HUD.Update(box) end
	local on = MoverShown(box)
	local was = m:IsShown()
	local changed = false
	if on then
		if box.foreign and (box.ghost or m.small) then GhostFit(box) end
		if Span(box) then
			changed = true
			-- (A housing or window it goes round says as it is put away or back.)
			local to = m.round
			if to ~= box and to ~= box.foreign then watch.Listen(to, box, false) end
		end
	end
	if on and box.foreign then
		-- (Whether the game is drawing it, or it is an empty place that was asked for.)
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
		Focus.Over(box, true)   -- (its caller nests the outlines: Focus.Nest)
		watch.dueSet[box] = nil   -- (stood over its piece just now)
	end
	if was ~= on then
		changed = true
		m:SetShown(on)
	end
	return changed, on and was
end

-- Every mover as it should stand now. The names are laid again only if something changed.
local function ShowMovers()
	local changed = false
	for _, box in ipairs(boxes) do
		if Show.Mover(box) then changed = true end
	end
	Focus.Nest(true)
	if changed then Plate.Dirty() end
end

-- The look. A piece is due as something says it changed: it is made (HUD.Create, HUD.Adopt), its box or the game's
-- frame shows, hides or is sized, it is moved, sized or scaled (bus), its sample comes or goes (Samples.Tell), a
-- layout is put on or the game lays its frames out again (every piece), or a target, focus, pet or group is taken
-- or lost (the pieces that can stand empty). A look stands each due piece's outline as it should be and over what
-- the piece draws, TURN ms of them, and lays the names if anything changed. It rests while nothing is due. Nothing
-- but the piece in hand moves while it is: what is due waits till it is let go.
-- (A pick stands its own piece: Focus.Pick.)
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
	Focus.Nest()   -- (only the places of those looked at read again)
	if i > watch.tail then watch.head, watch.tail = 1, 0 else watch.head = i end
	if changed then Plate.Dirty() end
	return watch.tail > 0
end)

-- What changes with no word said, looked at every SLOW seconds while Edit Mode is open: an owner's rule for its
-- piece (away, active, its ghost), a game frame faded out of sight, a housing come or gone, the strata and level of
-- what a piece draws (cells and buttons come and go), a piece seated or sized by its addon without a word. A piece
-- found otherwise than its outline is due; each outline is stood over its piece again in turn, TURN ms of them; and
-- the names are laid again if a piece stands otherwise than they were laid (Plate.Moved).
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
	-- (Every place read again: something may have moved with no word said.)
	Focus.Nest(true)
	Plate.Moved()
end)

-- Watches show/hide/size changes while Edit Mode is open. Never attaches script handlers to
-- Blizzard or scriptless frames: the engine rejects Blizzard's SetShown(secret)/SetSize(secret)
-- calls in combat when addon script handlers exist on those frames.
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

-- A target, focus, pet or group taken or lost while you arrange: the pieces that can stand empty are due.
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

-- A piece moved, sized or scaled: it is due. A layout put on, the game's frames laid out again: every piece.
for _, event in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RESIZED", "SHY_HUD_SCALED" }) do
	Shy:On(event, function(box) watch.Due(type(box) == "table" and box or nil) end)
end
for _, event in ipairs({ "SHY_HUD_PLACES", "SHY_HUD_RELAID" }) do
	Shy:On(event, function() watch.Due(nil) end)
end

-- The lines come up over LINE.FADE seconds as Edit Mode opens, and a found piece flashes (HUD.OpenAt): a driver
-- that runs only for those.
watch.FLASH = { ON = 0.18, TIMES = 2 }
function watch.Fade(k)
	for _, box in ipairs(boxes) do
		if box.mover then box.mover:SetAlpha(k) end
	end
	Plate.layer:SetAlpha(k)
	overlay:SetAlpha(k)
end
watch.runner = CreateFrame("Frame")   -- (its own frame: the watch hears the mouse)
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
			watch.flash = nil   -- (the piece in hand has the outline now)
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

-- Clicking the world lets go of the piece.
watch:SetScript("OnEvent", function(_, _, button)
	if button ~= "LeftButton" or not selected or HUD.InHand() then return end
	if GetMouseFoci()[1] == WorldFrame then Select(nil) end
end)

-- How much of a window stays on the screen across and down (its top edge always does): the clamp's rect is its
-- own less the rest (a positive left and bottom, a negative right, as the engine reads insets).
local REACH = 96
local function Reach(box)
	if Hand.slack[box] then return Hand.Slacken(box) end
	local w, h = box:GetWidth(), box:GetHeight()
	if issecretvalue(w) or issecretvalue(h) then return end
	local across, down = math.max(0, w - REACH), math.max(0, h - REACH)
	local top = 0
	-- (A window that turns over its header is kept on by its header, at whichever end it stands: UI.WindowFold.)
	if box.headClamp then top, down = box.headClamp(h) end
	box:SetClampRectInsets(across, -across, top, down)
end

-- Homes that go with what they stand by (`follow`). Nothing tells when that moves (the game's layout, a panel
-- that grows), so they are looked at twice a second, by one ticker for them all.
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

-- A whole screen laid in this call (a layout switched): what waits a frame to follow it is told now, in order, so the
-- screen is drawn once in its new shape. The bars' news first, then the housings round them, then SHY_SETTLED.
function HUD.Settled()
	if Shy.Bars and Shy.Bars.Flush then Shy.Bars.Flush() end
	if Shy.Housings and Shy.Housings.Measure then Shy.Housings.Measure() end
	Shy:Fire("SHY_SETTLED")
end

-- Whose piece it is: the addon whose file made it, through a kit of the core's or not (a window, a tray). Asked
-- from Create or Adopt alone: 1 is this, 2 is them, 3 their caller.
local function MadeBy()
	for level = 3, 6 do
		local addon = Shy.AddonOf(level)
		if addon ~= "ShyCore" then return addon end
	end
	return "ShyCore"
end

-- The top column's pieces (Top.lua): box -> the `top` it was made with. Kept here and written by Create alone, so
-- nothing a piece keeps on itself (a window's own `top`) can make it one.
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
			-- (The map placed or reshaped: at once, not at the next look.)
			Shy:On("SHY_MINIMAP_PLACED", HUD.Follow)
		end
	end
	box.awayFn = def.away
	box.secure, box.inCombat = def.secure, def.inCombat
	box.hang, box.window = def.hang, def.window
	-- Every window docks to another dragged beside it; `dock = false` keeps one free.
	box.dock = def.window and (def.dock or (def.dock ~= false and {} or nil)) or def.dock or nil
	box.host = def.host
	box.stack = def.stack == true or nil
	box.bars = def.bars == true or nil
	-- (Docked to a bar's group it reads as a part of its own: Housings.Apart.)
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
	columned[box], box.madePoint = def.top, def.point   -- madePoint: the place its own addon made it with
	box.emptyFn = def.empty or (def.top and def.top.empty) or nil
	box:SetSize(def.width, def.height)
	box.madeWidth = def.width
	box:SetFrameStrata("MEDIUM")
	box:SetClampedToScreen(def.place == nil)   -- (one its owner places stands where it is put)
	box:SetMovable(true)   -- for StartMoving (StartDrag)
	if box.window then
		-- A window comes over what else stands on its layer as it shows and when it is pressed, the game's bars
		-- and menu with the rest: as the game's own windows do.
		box:SetToplevel(true)
		windows[#windows + 1] = box
		windows.stale = true
		-- It may be carried partly off the screen (to lay it on what stands at the edge), never past its top edge
		-- and never past REACH of it each other way: its header can always be taken hold of again.
		Reach(box)
		box:HookScript("OnSizeChanged", Reach)
		-- Opened, a docked window is seated after what is docked beside it already; closed, the ones after it close up.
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
	box.addon = def.addon or MadeBy()
	HUD.Apply(box)
	HUD.Update(box)
	if def.shows and Shy.Visible then Shy.Visible.Piece(box, def.shows) end
	if def.top and Shy.Top and Shy.Top.Created then Shy.Top.Created(box) end
	if Shy.Chrome then Shy.Chrome.Apply(box) end
	-- (Heard from while Edit Mode is open: it hooks every piece as it opens.)
	if unlocked then watch.Hook(box) end
	watch.Due(box)
	return box
end

-- A window lies over the pieces of the screen. What a piece keeps above the game's frames on a layer of its
-- own (a drawer's pull, the catcher over what it has tucked away) gives way where one lies, or it would take
-- the window's clicks and draw across it.
-- A game window that is no piece of the screen (HUD.GripFrame's stand-in) is one too.
function HUD.Window(box)
	for _, each in ipairs(windows) do
		if each == box then return end
	end
	windows[#windows + 1] = box
	HUD.WindowsChanged()
end

-- A window came or went (its own OnShow and OnHide say so): the windows on screen are read again when next asked for.
function HUD.WindowsChanged()
	windows.stale = true
end

-- The windows on screen now: looked up once and kept until one comes or goes, or a moment has passed (one that came
-- unsaid). What asks as the mouse moves asks these few, not every window there is.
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

-- The mouse is on a window that shows.
function HUD.OverWindow()
	local seen = Showing()
	for i = 1, #seen do
		local over = seen[i]:IsMouseOver()
		if not issecretvalue(over) and over == true then return true end
	end
	return false
end

-- A window that shows lies over some of that rectangle (UIParent units).
function HUD.WindowOn(left, bottom, right, top)
	local seen = Showing()
	for i = 1, #seen do
		local l, b, w, h = Rect(seen[i])
		if l and l < right and l + w > left and b < top and b + h > bottom then return true end
	end
	return false
end

-- One of our windows is open. Open is on the screen: a window hung from a game window (the mailbox's, a vendor's)
-- keeps its own shown flag while the game's is shut. The game's windows held by their corners are left out: chat
-- and the meter stand there all the time.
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

function HUD.OpensUp(box)
	if not box or box.leader then return false end
	local saved = Saved(box)
	if saved and saved.x then return saved.foot == true end
	if DockSide(box) then return false end
	local p = box.foreign and box.given or box.defaultPoint
	return type(p) == "table" and type(p[1]) == "string" and p[1]:find("^BOTTOM") ~= nil
end

-- A `hang` box keeps its top edge (its foot, let go of low); a position saved without either gets its top recorded
-- once.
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

-- ShyCore's own adoption of a frame gives way to an addon's: the frame goes back to Blizzard's place
-- and size, so the new box reads Blizzard's anchors, and the old box is dropped.
local function Retire(box)
	box.retired = true
	for i, each in ipairs(boxes) do
		if each == box then
			table.remove(boxes, i)
			break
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
	-- (A piece is named in plain words: a frame's global name is no name for it.)
	local title = def.title
	if (title == nil or title == frame:GetName()) and HUD.Frames and HUD.Frames.Title then title = HUD.Frames.Title(frame) end
	-- A proxy: our fields live on this table and frame methods are forwarded, so nothing is written
	-- onto Blizzard's frame.
	local box = setmetatable({
		id = def.id, title = title, foreign = frame, activeFn = def.active, home = {},
		plain = def.plain, still = def.mover == false, editMode = def.editMode, generic = def.generic, ghost = def.ghost,
		group = def.group or (HUD.Frames and HUD.Frames.Group and HUD.Frames.Group(frame)) or nil,
		extent = def.extent, seatless = def.seat == false or nil, bars = def.bars == true or nil, host = def.host or nil,
		scalable = def.scale == true, homeScale = frame:GetScale(),
		addon = def.addon or MadeBy(),
	}, { __index = function(proxy, key)
		local value = frame[key]
		if type(value) ~= "function" then return value end
		-- One forwarder a method, kept: it looks the method up as it is called, so a hook added later
		-- still runs.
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

	-- Moved or resized by the player in Edit Mode: from then on Edit Mode's.
	local function Theirs()
		return box.editMode and frame.isSelected == true and EditModeManagerFrame:IsEditModeActive()
	end
	local function Taken()
		local saved = Saved(box)
		if saved then
			saved.x, saved.y, saved.top = nil, nil, nil
			-- (Docked by you, it comes off: Edit Mode's place is its own.)
			if saved.dockTo then saved.dock, saved.dockTo, saved.along = nil, nil, nil end
			Edge.Drop(saved)
		end
		Tidy(box)
		box.placed = nil
		if def.taken then def.taken(box) end
	end

	-- Record Blizzard's anchors as they are set, then re-apply ours.
	hooksecurefunc(frame, "ClearAllPoints", Shy.Clocked("hud: " .. tostring(def.id) .. " cleared by the game", function()
		if not box.applying and not box.retired then wipe(box.home) end
	end))
	hooksecurefunc(frame, "SetPoint", Shy.Clocked("hud: " .. tostring(def.id) .. " moved by the game", function(_, point, ...)
		if box.applying or box.retired then return end
		box.laid = (box.laid or 0) + 1   -- how often the game has placed it (HUD.Laid)
		if Theirs() and Saved(box) and (Saved(box).x or Saved(box).dockTo) then Taken() end
		-- While Blizzard re-sets anchors for a new scale it reads them back: ours, while it is placed.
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
		-- Edit Mode's SetScale is SetScaleBase, then each anchor set again for the new scale.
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
			-- A saved place is in the frame's own units: keep it where it was on screen at Blizzard's new size.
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
		-- Dragged in Edit Mode: its position is Edit Mode's from then on. Not every Edit Mode frame
		-- has OnDragStart (the objective tracker doesn't), and hooking a missing method errors.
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

-- A Blizzard frame whose width and height the player may set (the chat, the damage meter): kept in
-- its box's entry as w and h and put back whenever Blizzard sizes it. Sized by the player in Edit
-- Mode, it is Edit Mode's again. Whichever box owns the frame then holds the size.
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
		-- Blizzard sets one of the two at a time and reads the other back: ours, while one is kept (yours, or the
		-- size a home gives it). A lifted frame's height read back is short by the lift (HUD.Lift): never the game's own.
		local given = box.givenSize
		local keptW = saved and saved.w or (given and given[1])
		local keptH = saved and saved.w and saved.h or (given and given[2])
		local lift = box.lift or 0
		local short = lift > 0 and math.abs(h - ((keptH or own.h) - lift)) <= 0.5
		-- (So is the height its owner gives it, HUD.Tall.)
		local stood = box.tallAs ~= nil and math.abs(h - (box.tallAs - lift)) <= 0.5
		if not keptW or math.abs(w - keptW) > 0.5 then own.w = w end
		if not short and not stood and (not keptH or math.abs(h - keptH) > 0.5) then own.h = h end
		HUD.Apply(box)
	end))
	local box = owners[frame]
	if box then HUD.Apply(box) end
end

-- The width and height a sized frame keeps without its owner's height (HUD.Tall): yours, else its home's, else the
-- game's own. Its own units. nil for a frame that keeps none.
function HUD.KeptSize(box)
	local own = box and box.foreign and sized[box.foreign]
	if not own then return nil end
	local saved, given = Saved(box), box.givenSize
	if saved and saved.w and saved.h then return saved.w, saved.h end
	if given then return given[1], given[2] end
	return own.w, own.h
end

-- A height its owner gives an adopted, sized frame (the damage meter as tall as its bars), in its own units: it stands
-- so whatever height it keeps. nil gives the kept one back. Nothing is saved, and the same height asked again does
-- nothing. Asked in a fight, it waits for the fight's end.
-- You drag its height while it stands so: bus "SHY_HUD_TALL" (box, height) says the one dragged to, the owner's to
-- take. It is never kept (Grip.lua, KeepSize).
do
	local wants = {}   -- box -> the height asked in a fight (false: none)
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

-- An adopted frame standing `units` shorter from its foot, its top where it was (0: as placed). For a
-- moment only, and gliding (the chat window giving its foot to the edit box while it is typed in):
-- nothing is saved, and wherever the frame is placed, by the player, a home or the game, keeps it.
-- Units are the frame's own, as its anchor offsets are.
-- `foot`: called once, to move what is drawn to the frame's foot (the chat's panel, whose foot drops as far as the
-- window lifts). It runs after the frame stands lifted and before what is docked to it is placed again, so nothing
-- measures the two out of step: a bar docked under the panel, with no room to spare, would turn over to its top.
function HUD.Lift(box, units, foot)
	local frame = box.foreign
	units = math.max(0, math.floor((units or 0) + 0.5))
	if not frame or (box.lift or 0) == units then
		if foot then foot() end
		return
	end
	-- A lift starting on a frame standing where the game put it (nothing of ours placed it): its anchors read where it
	-- stands now, so it lifts from there. What was kept of them may be older (a place the game set past the hooks).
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
	-- A frame whose size is the game's: the size it had before the lift, to give back.
	if units > 0 and (box.lift or 0) == 0 and not sized[frame] then
		local w, h = frame:GetSize()
		if type(w) == "number" and type(h) == "number" and not issecretvalue(w) and not issecretvalue(h) then
			box.unlifted = { w = w, h = h }
		end
	end
	box.lift = units
	if not foot then return HUD.Apply(box) end
	-- (A frame that can't be moved now is placed once it can: HUD.Apply keeps it waiting.)
	if Busy(box) then
		HUD.Apply(box)
		return foot()
	end
	ApplyForeign(box)
	foot()
	-- (Docked, it is seated again by its panel, whose foot just moved.)
	if DockSide(box) and box ~= dragging then HUD.Apply(box) elseif Follow then Follow(box) end
end

-- An adopted frame standing where the game put it (nothing of ours placed, gave, lifted or sank it): its home read again from
-- its anchors now, and stood there, as a lift begins. The game may have placed it since it was adopted, past the hooks
-- (chat as the game lays its windows out after login): without this the next Apply would put it back where it was.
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

-- How far an adopted frame stands lifted from its foot now, in UIParent units (0: as placed). What measures
-- the frame to dock against it adds this back: the lift is a moment's, and the frame's place hasn't changed.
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

-- The frame's clamp is that region's rectangle, as insets from its own (in its units: a positive left and bottom,
-- a negative right and top, as the engine reads them).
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

-- A piece is kept whole on the screen, a window by a strip of it (Reach), a game frame as the game keeps it. Carried
-- with Shift it may go off the screen, all but a strip to take it by again (KEEP), and it stays where you let it go
-- (saved.off) until it is carried without Shift. on: loose so; else held as before. A game frame's own hold is
-- noted the first time and put back.
function Hand.Slacken(frame)
	local w, h = frame:GetWidth(), frame:GetHeight()
	if issecretvalue(w) or issecretvalue(h) then return end
	local across, down = math.max(0, w - KEEP), math.max(0, h - KEEP)
	frame:SetClampRectInsets(across, -across, -down, down)
end

-- What holds a piece on the screen besides its own frame: the frames inside it that the game clamps itself (the
-- damage meter's window, anchored to the meter's frame). Added to `list`, DEEP levels down.
Hand.DEEP = 2
function Hand.Clamped(frame, list, deep)
	local kids = { frame:GetChildren() }
	for i = 1, #kids do
		local kid = kids[i]
		if not kid:IsForbidden() then
			local clamped = kid:IsClampedToScreen()
			if not issecretvalue(clamped) and clamped == true and not (kid:IsProtected() and InCombatLockdown()) then
				list[#list + 1] = kid
			end
			if deep > 1 then Hand.Clamped(kid, list, deep - 1) end
		end
	end
	return list
end

-- box.slack: the frames let off the screen for it (none where nothing held it). Hand.slack[frame]: how the game
-- held that frame before, put back as it is held again (true: one of ours, held by our own rule).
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
			f:SetClampRectInsets(0, 0, f == box and box.over or 0, 0)
		end
	end
end

-- The piece in hand and what hangs from it, loose or held as Shift is (asked as Shift changes in a carry).
function Hand.Shift(box, on)
	Hand.Loose(box, on)
	for _, rider in ipairs(driver.riders or {}) do Hand.Loose(rider, on) end
end

-- Let go: off the screen with Shift held, it stays there (saved.off, read by HUD.Apply). Anything else, and what
-- hung from it, is held on the screen again.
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

-- Pieces whose body turns over their header where there's no room under it: box -> { region, tall, up }.
local turning = setmetatable({}, { __mode = "k" })
local TURN_STAY = 24   -- this much more room before it hangs down again: no flipping back and forth at the edge

-- Which way it hangs now. `say`: tell the bus when that changed (a drag); else the owner is placing it and knows.
local function Turn(box, say)
	local t = box and turning[box]
	if not t then return false end
	local _, bottom, _, height = Rect(t.region)
	if bottom then
		local up
		if box.standsUp then
			-- (Its giver stands it over its header: there while the screen has room for it there.)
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

function HUD.Turns(box, region, tall)
	local was = turning[box]
	turning[box] = region and { region = region, tall = tall, up = was and was.up or false } or nil
	if box.foreign then HUD.KeepOnScreen(box.foreign, region) end
end

-- (Asked on every frame of a drag: the bus told the moment it turns.)
function HUD.DragTurn(box)
	if turning[box] then Turn(box, true) end
end

function HUD.TurnedUp(box)
	return Turn(box, false)
end

-- Whether a housing's region was laid another way since this was last asked: by other anchors, or as far off them
-- as it wasn't. (A piece docked to it hangs from the frame it stands on, by how far it was set in then: HUD.HangFrom.)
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

function HUD.SetHousing(frame, region)
	local was = housings[frame]
	housings[frame] = region
	local relaid = region ~= nil and Hand.Relaid(region)
	local box = HUD.Adopted(frame)
	if not box then return end
	watch.Due(box)   -- (its outline goes round the housing)
	-- (The same housing told again, laid another way: what is docked to it is hung again where it stands now.)
	if was == region and relaid and Follow then Follow(box) end
	-- (What is docked to it hangs from its housing, and it docks by its housing itself: another one, and all are hung
	-- again.)
	if was == region or not Follow then return end
	if DockSide(box) and box ~= dragging then HUD.Apply(box) else Follow(box) end
end

-- The panel's region while it shows; nil otherwise.
function HUD.HousingOf(frame)
	local region = housings[frame]
	if region and region:IsShown() then return region end
	return nil
end

-- Several game frames in one panel (the action bars in their housing): to every other piece they are that panel.
-- It docks to the panel's edges and lines up with them, a seam off its border, and follows it as it grows. Each
-- frame keeps its own outline and handles, and the frames meet each other as themselves.
--   region   the panel as it is drawn. Whoever tells it takes it back when the panel is drawn no more
--   frames   the game frames in it. The first speaks for the panel: the rest offer no seat of their own.
--            nil or none: the panel holds nothing, and its frames stand alone again
--   title    the panel's name in a seat's words ("under the action bars")
-- Told again whenever the frames in it change. The same panel and frames told twice does nothing.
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
	-- What hangs from one of them hangs from the panel now, or from the frame again. (One in a fight waits: Apply.)
	if dragging then return end
	for _, box in ipairs(boxes) do
		local by = box.dockedBy
		if by and by.foreign and touched[by.foreign] and DockSide(box) then HUD.Apply(box) end
	end
end

-- What `other` is to `box`, whichever frame of a panel it is: the panel, else its face (a size matched to it).
function HUD.FaceFor(other, box)
	local block = Hand.Block(other, box)
	return block and block.region or Face(other)
end

-- Whether a docked piece hangs from what it is hung from now (ApplyDocked): the face of the piece it stands by, or the
-- housing that one stands in. False while it hangs from the other of the two: the housing came or went since.
function HUD.HungRight(box)
	local by = box.dockedBy
	if not by or box:GetNumPoints() ~= 1 then return true end
	local _, to = box:GetPoint(1)
	if issecretvalue(to) then return true end
	-- (A face that is no frame is hung from as its frame: HUD.HangFrom.)
	if to == HUD.HangFrom(box, HostFace(by, box)) then return true end
	local plain = by.foreign and (HUD.HousingOf(by.foreign) or by.foreign) or Face(by)
	return to ~= HUD.HangFrom(box, plain) and not (Shy.Housings and Shy.Housings.Is(to))
end

-- The panel `frame` stands in with others: its region, and the frame that speaks for it. nil alone.
function HUD.BlockOf(frame)
	local block = Hand.blocks[frame]
	if block then return block.region, block.lead end
	return nil
end

-- A press on a header is a drag only once the mouse moves (Press), as on anything else that carries a box: a click
-- there takes nothing in hand and says nothing moved.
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
-- A left press on what drags a box out of Edit Mode: a frame given to HUD.Manage, or the box's drag handle
-- (Grip.lua). UI.Pull decides when the press is a drag (Press). In Edit Mode the box's outline drags it, so
-- nothing is taken here. A box held by the screen's lock shows its padlock. Returns true if the press was taken.
function Header.Take(box)
	box.wasDragged = false
	if box.still or box.carried then return false end
	-- (A box that is part of another piece: that piece moves, and that piece is what the lock holds.)
	local held = Lead(box)
	if unlocked or not Active(box) or Busy(held) then return false end
	if Held(held) then
		if HUD.OnLocked then HUD.OnLocked(held) end   -- its corner shows the padlock (Grip.lua)
		return false
	end
	Press(box)
	return true
end

function HUD.DragHandle(box, handle)
	-- A piece its own header drags is a window to you: moved at any time, so it has no mover while the screen is
	-- arranged, and isn't brought up for it (MoverShown, HUD.Update).
	box.ownDrag = true
	if box.mover then box.mover:Hide() end
	handle:EnableMouse(true)
	handle.shyDrags = box
	handle:SetScript("OnMouseDown", Header.Down)
	handle:SetScript("OnMouseUp", Header.Up)
	-- (The bar itself is no stop of the gamepad's navigation; what stands on it, the × and the tabs, still is.)
	Shy.UI.PadSkip(handle, true)
end

-- A control that stands on a window's title bar (a button, the words that open a menu). Pressed and
-- let go it is clicked as ever; pressed and moved (UI.Pull) it drags the box like the bar under
-- it, and HUD.WasDragged(box) is then true in its click handler, which must do nothing. Like the bar it
-- drags at any time. Call it after the control's own scripts are set.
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
	-- A dragged frame's mouse-up sometimes never comes (see StartDrag): the control is let go all the same,
	-- so it doesn't stay looking pressed.
	Shy:On("SHY_HUD_MOVED", function(moved)
		if moved ~= box or not held then return end
		local up = control:GetScript("OnMouseUp")
		if up then up(control, "LeftButton") end
	end)
end

-- An edit box on a window's title bar (a search box). While nobody types in it a cover lies over it: a
-- click on the cover puts the cursor in the box, a press that moves drags the box's window. While it is
-- typed in the cover is away and the mouse is the edit box's, to place the cursor and select text. `over`
-- is what the cover lies over when that is more than the edit box (the plate it is set in). Call it after
-- the edit box's own focus scripts are set. Returns the cover.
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

-- `frame` defaults to the box. A press becomes a drag only as UI.Pull decides, so clicks still
-- reach the frame. Not for secure boxes: their buttons take the mouse. The menu's entries are also
-- offered by the box's mover in layout mode. `menu` false: the frame only drags the box (a frame with
-- a right-click of its own: a chat tab). `when`: a function; the frame does neither while it is false.
-- What a right-click on a part of a piece opens, kept for the gamepad: X opens the same menu (the footer reads
-- HUD.MenuOf). HUD.MenuOn(frame, open) names it for a part whose right-click an addon wires itself.
local menus = setmetatable({}, { __mode = "k" })
function HUD.MenuOn(frame, open) menus[frame] = open end
-- The menu of the part `at` or the nearest part round it, up to `stop`, or nil.
function HUD.MenuOf(at, stop)
	local f = at
	while f do
		local open = menus[f]
		if open then return open end
		if f == stop then return nil end
		f = f:GetParent()
	end
end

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
		-- (Another button pressed while a box is pressed or in hand is not a new press. It is remembered, so letting
		-- that button go opens no menu, also when the drag has ended by then.)
		if button ~= "LeftButton" and (dragging or pending) then
			box.pressedOver = button
			return
		end
		box.wasDragged, box.pressedOver = false, nil
		if button ~= "LeftButton" or (when and not when()) then return end
		Header.Take(box)
	end)
	frame:HookScript("OnMouseUp", function(_, button)
		-- (Read before the drag ends.)
		local carried = dragging ~= nil or box.pressedOver == button
		if box.pressedOver == button then box.pressedOver = nil end
		StopDrag()
		if button ~= "RightButton" or carried or menu == false or unlocked or not Active(box) then return end
		if when and not when() then return end
		OpenMenu(box, frame, menu)
	end)
end

-- What a window holds: a right-click opens the box's menu, as its header's does, but a press never drags it. A
-- window moves by its header alone (its header's menu stays the box's).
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

-- A row inside a piece, right-clicked: the box's menu hangs from the row, which is shown held down while it is
-- open. menu(root): the row's own entries, written first (a title of its own names the row).
function HUD.RowMenu(box, row, menu)
	OpenMenu(box, row, menu, row)
end
-- Opens the box's whole menu from a button of the piece (a header's cog): the same menu as its right-click.
function HUD.ButtonMenu(box, button)
	OpenMenu(box, button)
end

function HUD.WasDragged(box)
	return box.wasDragged == true
end

-- How far a column stands over the box that is its foot, in the box's units: told as it changes. Placed by you, its
-- top stays where it is as it grows and shrinks, and never leaves the screen. True when the box was placed again.
function HUD.SetOver(box, over)
	local saved = Saved(box)
	local placed = saved ~= nil and saved.x ~= nil and dragging ~= box
	-- (An entry from before says no height: the one it has now.)
	if placed and not saved.over then saved.over = over end
	if box.over and math.abs(box.over - over) < 0.01 then return false end
	box.over = over
	if not Hand.slack[box] then box:SetClampRectInsets(0, 0, over, 0) end
	if not placed then return false end
	HUD.Apply(box)
	return true
end

-- The mover over another frame than the box: a deck whose base is only an anchor under its column.
function HUD.Cover(box, frame)
	box.cover = frame   -- and its edges are the box's, for whatever lines up with it (Snap)
	local m = box.mover
	if not m then return end
	m.round = frame
	m:ClearAllPoints()
	m:SetPoint("TOPLEFT", frame, "TOPLEFT")
	m:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
end

-- Keeps the box where it stands as a position the player set (IsPlaced): a docked box taken out of
-- its deck stays put while the deck goes on without it.
function HUD.Release(box)
	if Busy(box) or not Rect(box) then return end
	HUD.SetCarried(box, false)
	Remember(box)
end

-- A carried box is moved by another piece (docked in a deck): no mover of its own and nothing snaps
-- to it, but unlike a `still` box it keeps its own size and lock.
function HUD.SetCarried(box, on)
	on = on and true or false
	if box.carried == on then return end
	box.carried = on
	if box.mover then box.mover:SetShown(MoverShown(box)) end
end

function HUD.GoesWith(box, other) box.goesWith = other end
-- A led box is part of its leader. Nothing of its own is kept: its entry goes (a place, size or lock from
-- before). Its owner gives it its home and size (SetHome) as the leader moves and sizes.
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

-- Syncs the drag grab offset after a dragged piece repositions itself (e.g. a shelf flipping around its handle).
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

-- A piece is in hand: dragged, or sized by one of its handles (Grip.lua's HUD.Sizing). The mouse is that
-- piece's until it is let go: what comes up under the mouse (a drawer out of its pull) stays as it is.
local hands = { n = 0 }   -- what else is carried by the mouse (HUD.Hand), by who said so
function HUD.InHand()
	-- (Whatever else is carried is carried with a button down: one never told let go of holds nothing back.)
	return dragging ~= nil or (hands.n > 0 and IsMouseButtonDown()) or (HUD.Sizing ~= nil and HUD.Sizing() == true)
end

-- Nothing pops up while a piece is in hand: the game's tooltip and our hovers keep away till it's let go.
function HUD.Hush()
	if Shy.Hover then Shy.Hover.Close() end
	GameTooltip:Hide()
end

-- Something that is no piece is carried by the mouse (a tab of the chat's, a conversation), or is let go of: in hand
-- as a piece is, so nothing pops up and no handle offers itself until then. `who` names the one carrying.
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

-- Temporarily anchors a box to another (so the engine drags them together); HUD.Apply undoes it.
-- x and y are in the box's own units. A game frame the fight locks stays where it is till the fight ends.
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
	local edge = Edge.hosts[id]   -- (the screen's top or bottom, by its id)
	if edge then return edge end
	for _, box in ipairs(boxes) do
		if box.id == id then return box end
	end
end

-- Which edge or middle of the screen a piece is nearest, each way, and how far its own edge or middle stands from
-- it: across ("LEFT", "RIGHT", "CENTER") and x, up ("BOTTOM", "TOP", "CENTER") and y, then its face's width and
-- height. Inward from an edge; from the middle, right and up.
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

-- The empty room in the screen's middle: what no piece on screen (windows aside) stands in, a seam clear of
-- them. First the pieces across the middle (the top column, the bars) close it from above and below, then
-- the ones beside that band (the minimap's column, chat's, the meter's) from the sides. Returns its left,
-- bottom, right and top in UIParent units. `except`: a box to leave out (the window to be stood there).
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

-- A window's own spot at the screen's bottom right, on no piece of the screen: CORNER.pad in from the corner, stepped
-- left past what stands down the right edge (the side bars, their racks) and up over what lies along the bottom (the
-- bars, chat, the meter), CORNER.gap clear of each. w, h: its size on the screen (UIParent units). `except`: the window
-- itself. Returns its left, bottom, right and top (UIParent units, whole), or nil with no such spot: the window anchors it
-- by whichever corner it hangs from.
-- (The game's own pieces count too, adopted or not: every action bar, and these.)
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
		-- (Up over it while there's room above it; a piece too tall for that, the side bars, it steps left of.)
		if hit[4] + gap + h <= sh * CORNER.high then bottom = hit[4] + gap else right = hit[1] - gap end
	end
	return nil
end

function HUD.IsPlaced(box)
	if box.leader then return false end
	local saved = Saved(box)
	return saved ~= nil and saved.x ~= nil
end

-- How far its home stands from where the player put it. What stands by a piece goes by its home, so moving the
-- piece moves only the piece. game: how far the game's own anchors stand from where it is now, whoever seated it
-- (an addon of ours that steps it in measures from there, so it can step back out).
function HUD.HomeShift(box, game)
	-- (Dragged, it is off its home already, kept or not: what goes by its home stays there all through the drag,
	-- not only once you let go. Else it follows the drag, then jumps back. Sized at home, it stays at home: Grip.lua.)
	if not (box and (game or HUD.IsPlaced(box) or dragging == box)) then return 0, 0 end
	local left, bottom, width, height = Rect(box)
	-- (Asked for the game's anchors, nil where they can't be told: more than one, or not on the screen itself.)
	if not left then if game then return nil end return 0, 0 end
	local hl, hb = HomeAt(box, width, height, game)
	if not hl then if game then return nil end return 0, 0 end
	return hl - left, hb - bottom
end

-- Has the player made the box their own: placed it, sized it, scaled it or docked it elsewhere (what Tidy
-- keeps an entry for, but a lock).
function HUD.IsChanged(box)
	if box.leader then return false end
	local saved = Saved(box)
	if not saved then return false end
	if saved.x or saved.w or saved.dock ~= nil then return true end
	return saved.scale ~= nil and math.abs(saved.scale - (box.foreign and (box.homeScale or 1) or 1)) > 0.001
end

-- Where the player put a box, as a copy to keep somewhere else (nil: they didn't), and given back: for a
-- place that is the player's screen's rather than a profile's (the setup window, opened as profiles change).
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
	-- (A place of its own: one that docks stands free there.)
	if box.dock then saved.dock, saved.dockTo, saved.along = false, nil, nil elseif saved.dockTo then Loosen(box) end
	HUD.Apply(box)
end

-- Nothing is kept of where a game frame stands, and it stays where it is: the game's to place again (a whisper's
-- window given to someone else). False while it can't be moved (a fight).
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
	-- (Off its host's frame and on the screen by itself, then that is its home.)
	if left then Place(box, left, bottom) end
	box.dockedOn, box.dockedBy, box.placed = nil, nil, nil
	HUD.Settle(box)
	return true
end

-- A game frame stands as another did: its place or its dock, where along the side, off the screen or not. What was
-- docked to the other is docked to it now, and nothing is kept of the other's place (one chat window opened in
-- another's stead: lay it out as big first). False while either can't be moved (a fight).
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
	-- (What hung from the other hangs from this one.)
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
		-- (The other stood where the game had it: so does this one, nothing kept.)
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

-- The home is the box's default position and what reset returns it to; a position the player set
-- wins. point: { boxPoint, screenPoint, x, y }. For an adopted frame, nil returns it to Blizzard's anchors.
-- scale: the size the home comes at (an adopted frame's, on Blizzard's own), until the player sizes it.
-- A box that follows (`follow`) stays where it is given; nil hands it back to its own.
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
	watch.Due(box)   -- (seated by an addon of ours, a game frame has no outline of its own)
end

-- A game frame an addon of ours seats (SetHome with a point): where it stands is that addon's to say, never the
-- game's layout.
function HUD.Seated(box)
	return box.foreign ~= nil and box.given ~= nil
end

-- What of a game piece ours decides, so the game's own settings for it change nothing: its place (an addon of ours
-- seats it) and its size (a handle of ours, or its addon, gives it one). Returns place, size.
function HUD.Decides(box)
	if not box.foreign then return false, false end
	local how = HUD.SizeHow and HUD.SizeHow(box)
	return HUD.Seated(box), box.ownSize == true or how == "flow" or how == "shape"
end

-- How often the game has placed an adopted frame: the same before and after, the game left it where it was.
function HUD.Laid(box)
	return box.laid or 0
end

-- The game laid its frames out again (a layout read anew): every one of its frames ours places or seats goes back
-- now, in the same frame, and whoever parks one of its own is told (bus "SHY_HUD_RELAID").
function HUD.Relaid()
	for _, box in ipairs(boxes) do
		if box.foreign and not Busy(box) then HUD.Apply(box) end
	end
	Shy:Fire("SHY_HUD_RELAID")
end

-- The point a piece's place holds it by, where that isn't its home's corner: said by whoever gives it its home (a
-- map stood on the floor is held by its foot, in the floor's middle by its foot's middle). Sized by a handle, it grows
-- away from that point and stays in its place (Grip.lua's HUD.Hold). Let go, its home moves to where it stands
-- (HUD.KeepHeld), so nothing jumps and its giver has nothing to chase. nil takes it back.
function HUD.HeldBy(box, point)
	box.heldBy = point
end

-- A game frame with a home given (HUD.SetHome), held off it by a handle: its home moves by as far as it stands off
-- it, so it stays where it is. The frame's offset from what the eye sees (the map's panel) changes with its size, so
-- the old home would put it somewhere else. The giver reads the new home back from box.given.
function HUD.KeepHeld(box)
	local p = box.foreign and box.given
	if not p then return end
	local left, bottom, width, height = Rect(box)
	if not left then return end
	local hl, hb = HomeAt(box, width, height)
	if not hl then return end
	-- (Applied, a home is raised by the frame's lift too: ApplyForeign.)
	hb = hb + Rise(p[1]) * (box.lift or 0) * Scaled(box)
	local dx, dy = left - hl, bottom - hb
	if math.abs(dx) < 0.01 and math.abs(dy) < 0.01 then return end
	box.given = { p[1], p[2], p[3] + dx, p[4] + dy }
end

-- A piece that turns (HUD.Turns) stood over its header by whoever gives it its place, whatever room is under it: a
-- map on the floor, its header the bar at its foot. It hangs under it again only with no room over it. nil or
-- false: by the room under it, as any other.
function HUD.StandsUp(box, up)
	up = up and true or nil
	if box.standsUp == up then return end
	box.standsUp = up
	HUD.DragTurn(box)   -- (told on the bus if it turned)
end

-- The width a box's place gives it (a column's). `own`: no place gives it one any longer, and `width` is the
-- one it had before; a box that keeps a width of the player's wears that instead, so it is always told.
function HUD.Fit(box, width, own)
	if box.fitFn and (own or math.abs(box:GetWidth() - width) > 0.5) then box.fitFn(box, width, own) end
end

function HUD.SetDocked(box, on, hold)
	on = on and true or false
	box.dockedHold = on and hold or nil
	if box.docked == on then return end
	box.docked = on
	if box.dockedFn then box.dockedFn(box, on) end
end

-- A `still` box is built into another piece and moves with it: no mover, nothing snaps to it, and
-- its saved position and scale are dropped.
function HUD.SetStill(box, on)
	on = on and true or false
	if on then
		local saved = Saved(box)
		if saved and (saved.x or saved.scale) then
			saved.x, saved.y, saved.top, saved.scale = nil, nil, nil, nil
			Edge.Drop(saved)
			HUD.Apply(box)
		end
	end
	if box.still == on then return end
	box.still = on
	if box.mover then box.mover:SetShown(MoverShown(box)) end
	Shy:Fire("SHY_HUD_STILL", box)
end

-- A box's scale as its owner's setting has it (a window's Scale): kept as its own, and drawn so now.
function HUD.SetScale(box, scale)
	box.givenScale = scale
	local saved = Saved(box)
	if saved then saved.scale = scale end
	HUD.Apply(box)
end

-- Drops the saved position (back to its home); lock is kept, and scale unless `size`.
-- Every piece's saved place and size as they stand, whole, and put back exactly (a layout tried and let go of:
-- ShyDock's preview). HUD.Places() -> a copy; HUD.PutPlaces(copy) puts each piece's entry back and places it again (a window keeps where it stands).
-- (A copy says each place by x, y and top alone: the edge a piece holds is worked out where it is put back.)
function HUD.Places()
	local kept = Shy.CopyTable(core.db.hud or {})
	for _, saved in pairs(kept) do
		if type(saved) == "table" then
			local over = saved.over   -- (y is the foot of a column this tall)
			Edge.Drop(saved)
			saved.over = over
		end
	end
	-- (A stack's order goes with it. Bars docked by code have no order written, only when each was last shown, so
	-- put back they would stack in the order they happen to show. Each is kept at its place in its stack now.)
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
-- (A window stays where it stands now: what is put back is the screen's pieces, never a window you moved since, setup's
-- own among them.)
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
	-- (The side a piece stood docked on is read again from its entry put back, never kept from the layout let go of.)
	for _, box in ipairs(boxes) do
		if not box.window and box.dockedOn then
			box.dockedOn, box.dockedBy, box.dockedLevel = nil, nil, nil
		end
	end
	for _, box in ipairs(boxes) do
		if not box.window then HUD.Apply(box) end
	end
	-- (Another screen altogether: a step from before it would put pieces back into one that is gone.)
	if HUD.Undo then HUD.Undo.Restart() end
	-- (What stands by those pieces looks again.)
	Shy:Fire("SHY_HUD_PLACES")
end

-- One piece's entry put back as HUD.Places gave it (nil: it had none), and the piece placed again.
function HUD.PutPlace(box, saved)
	if not (box and box.id) or box.window then return end
	core.db.hud[box.id] = type(saved) == "table" and Shy.CopyTable(saved) or nil
	box.dockedOn, box.dockedBy, box.dockedLevel = nil, nil, nil
	HUD.Apply(box)
end

function HUD.Forget(box, size)
	local saved = Saved(box)
	if not saved then return end
	saved.x, saved.y, saved.top, saved.foot, saved.snug, saved.dock, saved.dockTo, saved.along, saved.order, saved.off =
		nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
	Edge.Drop(saved)
	if size then saved.scale, saved.w, saved.h = nil, nil, nil end
	HUD.Apply(box)
	if Edge.links and Edge.links.byId[box.id] then Edge.SyncGroup(box) end
end

-- A piece's own entry (ShyCoreDB.hud), made if `make`: one that places itself (`place`) keeps its numbers in it, so
-- they go with every layout, undo and reset as every piece's place does. nil without one.
function HUD.Entry(box, make)
	if not (box and box.id) then return nil end
	local hud = core.db.hud
	if make and type(hud[box.id]) ~= "table" then hud[box.id] = {} end
	local saved = hud[box.id]
	return type(saved) == "table" and saved or nil
end

-- A width and height you gave a box let go of; its place kept. True when it had one.
function HUD.ForgetSize(box)
	local saved = Saved(box)
	if not (saved and (saved.w or saved.h)) then return false end
	saved.w, saved.h = nil, nil
	HUD.Apply(box)
	return true
end

-- Windows that are pages of one conversation share one top-left slot: dropping or resetting any member syncs the rest,
-- and existing saves reconcile once per account (`flag`, via core:Once).
Edge.links = { groups = {}, byId = {}, busy = false }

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
	saved.dock = (not target or target.dock ~= nil) and false or nil
	saved.dockTo, saved.along, saved.snug, saved.order, saved.off = nil, nil, nil, nil, nil
	Edge.Drop(saved)
end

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

-- A `dock` window docked on `side` ("LEFT", "RIGHT"; true: the side it stood on last, else its made one), or
-- free where it stands now (false).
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

-- Docks a piece to `host` on `side` ("BOTTOM" when not given), as dropping it there does. No host: back to the host
-- and side it was made for. Returns false and the rule's name (HUD.Refused) when the two may not dock.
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

-- The piece it is docked to now, nil while it stands free.
function HUD.HostOf(box)
	if not DockSide(box) then return nil end
	return Host(box)
end

-- The piece whose place it stands in while that one is switched off (Vacant), else nil.
function HUD.Vacated(box) return Vacant(box) end

-- Whether a `stack` piece takes its room now: it shows, or only its "when it shows" rule hides it (seq.Stands).
function HUD.TakesRoom(box)
	return seq.Stands(box)
end

-- The saved entry of a piece that no longer exists (`from`, its id) goes to the piece that replaced it (`id`), where
-- that one has none of its own. Returns true when an entry was moved. Call it before the piece is made.
function HUD.Inherit(id, from)
	local hud = core.db.hud
	local was = hud[from]
	if not was then return false end
	hud[from] = nil
	if hud[id] then return false end
	hud[id] = was
	return true
end

-- The height the `stack` pieces docked on `side` of `host` take, seams included, in UIParent units. 0: none.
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

-- The side a `dock` window stands on beside its host now (it takes the other where its own has no room),
-- nil while it stands free.
function HUD.Docked(box)
	if not DockSide(box) then return nil end
	return box.dockedOn
end

-- The piece you docked `box` to by hand (another than the one it was made for), nil otherwise. Whoever arranges the
-- screen leaves such a piece where it hangs, as it does a piece you placed (HUD.IsPlaced).
function HUD.DockedByHand(box)
	local saved = Saved(box)
	if not (saved and saved.dockTo and DockSide(box)) then return nil end
	return Host(box)
end

-- What a piece stands against, where it stands or, in your hand, where it would land: the side of it facing its host
-- (docked, or about to dock) and, over or under the host, the edge it lines up with ("LEFT" or "RIGHT"). Free, the
-- side of it touching another piece's edge or the screen's, a seam off at most and level with it somewhere along
-- ("LEFT" or "RIGHT", the nearer). nil where nothing is.
function HUD.Against(box)
	if dragging == box and box.docking then return OTHER_SIDE[box.docking[1]], box.docking[3] end
	if dragging ~= box and DockSide(box) and box.dockedOn then return OTHER_SIDE[box.dockedOn], box.dockedLevel end
	-- (At its own home it rests against nothing it was put by.)
	if dragging ~= box and not HUD.IsPlaced(box) then return nil end
	local l, b, w, h = Rect(Face(box))
	if not l then return nil end
	if dragging == box and box.landAt then
		local bl, bb = Rect(box)
		l, b = l + box.landAt[1] - bl, b + box.landAt[2] - bb
	end
	local Try = Hand.Nearer
	local side, near = Try(nil, nil, "LEFT", math.abs(l))
	-- (In hand, the others as they were taken: nothing else moves meanwhile.)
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

-- Of the side found so far and one more `d` away: the nearer, within a seam and a unit (HUD.Against).
function Hand.Nearer(side, near, s, d)
	if d <= SEAM + 1 and (not near or d < near) then return s, d end
	return side, near
end

function HUD.IsUnlocked() return unlocked end

-- The screen's lock, saved: on, nothing is dragged or sized out of layout mode (Held). Says so on the bus
-- ("SHY_HUD_LOCK", on).
function HUD.Locked() return core.db.locked == true end
HUD.Holding = Holding

-- A lock a piece once kept of its own is let go as the saves load, in every layout and profile: the screen's is
-- the one lock now. An entry it leaves empty goes.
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

-- Whether locked pieces show padlock badges and corner lock handles out of Edit Mode (off by default so locked
-- pieces never intercept clicks). Opt-in via the minimap lock menu.
function HUD.LockHints() return core.db.lockHints == true end
function HUD.SetLockHints(on)
	on = on and true or false
	if HUD.LockHints() == on then return end
	core.db.lockHints = on or nil
	Shy:Fire("SHY_HUD_LOCK", HUD.Locked())
end

-- A piece that stands over the game's windows (dialog strata and up) steps down to the movers' while
-- the screen is being arranged: Edit Mode's panel and the piece editor are dialogs and stay on top.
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

-- Samples: while you arrange, a piece of ours with nothing to draw shows its example: itself as it really looks, in
-- its own place at its own size, with made-up content, under the same fade and name as every piece. One way for
-- every piece: `sample = function(on, box) end` on its def (Create, Adopt); HUD.Sample(box, fn) for a piece made
-- before its sample is known. A sample follows the piece being asked for (Show.Asked: its group is on, it was
-- found, it is picked): fn(true) as it is, fn(false) as it no longer is, as Edit Mode closes, as a fight starts
-- and while the screen is shown bare (HUD.Bare). A sample is never saved: fn writes no setting. A piece asks
-- HUD.Sampling(box) for whether to show made-up content, in its `shown` too: that is asked again after each fn.
-- (Asked with no box, the answer is for the piece being told or asked just then.) A piece with no sample asks the
-- same and stands as it does in a fight (a row held open, a strip of real buttons). HUD.Asked(box): whether a piece
-- is asked for at all.
-- HUD.Samples(): the ids of the pieces that have one, in the order told.
-- The rule: one piece, one sample, where it shows in play. Never a set of examples, never anything that stands
-- where no piece stands, never over another piece's sample. What has no place on the screen has no sample. A
-- sample busier than play is too much: the outline does.
function Samples.Sampled(box)
	local entry = box.id and Samples.by[box.id]
	return entry ~= nil and entry.on == true
end

-- Whether a piece's sample is to stand now.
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
	-- (What it draws came or went: its piece is due, every piece where the sample is no one piece's.)
	watch.Due(entry.box)
end

-- One piece's sample, as the piece is asked for or let go.
function Samples.Follow(box)
	local entry = box.id and Samples.by[box.id]
	if not entry or box.retired then return end
	local on = Samples.Wants(entry)
	if (entry.on == true) ~= on then
		Samples.Tell(entry, on)
		Shy:Fire("SHY_HUD_SAMPLES", Samples.on)
	end
end

-- Whether pieces show made-up content at all just now. Settled before the pieces are asked whether they show: one
-- kept for a fight answers by it (HUD.Sampling in its `shown`).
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

-- (`later`: said as the piece is being made, so it stands a frame on, once its maker has the piece.)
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

-- Whether a piece shows made-up content now. No box: the piece being told or asked just then; out of any such
-- moment, whether any sample is up.
function HUD.Sampling(box)
	box = box or Samples.asking
	if not box then return Samples.on and Samples.up > 0 end
	return Samples.on and Show.Asked(box)
end

function HUD.Asked(box)
	return Show.Asked(box)
end

-- Whether a piece is part of the layout, visible right now or not. Placement code asks this, not IsVisible.
-- comes: also count a hidden game frame (one the game shows by itself, like the pet bar).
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
-- Show: what comes up that play isn't drawing
---------------------------------------------------------------------------
-- Edit Mode traces the screen as you play it. Every piece names its group in its def (`group`); a game frame's comes
-- from its Edit Mode system (Frames.lua). A piece of the screen ("screen": one you see as you play) is always up
-- there, as in a fight. One that waits for an occasion (a target, a party, loot, an alert) comes up only when asked
-- for: its group is switched on (the rail's Show), it was looked for by name, or it is the one picked. The switches
-- start with Target and focus, Cast bars, Party and Raid on, for everyone. They are ours, kept with the profile.
-- A piece switched off in its own settings (its `switch`) is no piece of the screen: not up, and not counted in
-- its group. Found by name or picked it is up all the same, grey, so it can be switched on.
--   HUD.Groups() -> { { id, label, count, on }, ... }   the groups in the rail's order, then Everything
--   HUD.SetGroup(id, on)
--   Bus "SHY_HUD_GROUPS" when a group changes.
Show.ORDER = { "target", "cast", "buffs", "party", "raid", "pet", "boss", "special", "alerts", "loot", "trackers" }
Show.LABEL = { target = "Target and focus", cast = "Cast bars", buffs = "Buffs and debuffs", party = "Party", raid = "Raid",
	pet = "Pet", boss = "Boss and arena", special = "Special bars", alerts = "Alerts and warnings", loot = "Loot",
	trackers = "Trackers", everything = "Everything" }
Show.ALWAYS = "screen"
Show.START = { target = true, cast = true, party = true, raid = true, loot = true }

function Show.Kept()
	return core.db.hudUp or Show.START
end

-- A piece of the screen: always up in Edit Mode. One that names no group is taken for one, so it can be reached.
function Show.Screen(box)
	return box.group == nil or box.group == Show.ALWAYS
end

function Show.On(group)
	-- (Opened for one piece: the groups wait until a switch is touched.)
	if Show.only then return false end
	local kept = Show.Kept()
	return kept.everything == true or (group ~= nil and kept[group] == true)
end

-- Switched off in its own settings, and neither picked nor found.
function Show.Off(box)
	local switch = box.switch
	if not switch or switch.get() then return false end
	return not (box == selected or box == dragging or box.found)
end

function Show.Asked(box)
	if not unlocked or HUD.bare then return false end
	if box == selected or box == dragging or box.found then return true end
	if Show.Off(box) then return false end
	return Show.Screen(box) or Show.On(box.group)
end

-- A piece of ours whose own header is up names itself: it counts as drawn, whatever is in it. (Asked as the piece
-- is about to show: its header's own switch is read, and its housing's when that is another frame.)
function Show.Headed(box)
	if box.foreign then return false end
	local g = HUD.Grip and HUD.Grip(box)
	local on = g and g.on or box
	local strip = on.shyStrip
	return strip ~= nil and not on.shyHeadless and strip:IsShown() and (on == box or on:IsShown())
end

-- A piece asked for, or no longer: it and its sample follow.
function Show.Follow(box)
	if not unlocked then return end
	Samples.Follow(box)
	if box.foreign then
		if box.mover then box.mover:SetShown(MoverShown(box)) end
	else
		HUD.Update(box)
	end
end

-- Whether a piece can come up at all: it has an outline of its own, and a game frame that is away has a place to show.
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

-- How many groups are switched on, and whether Everything is: read with nothing made.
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

-- Whether Edit Mode was opened for one piece (HUD.OpenAt): the groups that are switched on wait, so that piece
-- comes up and nothing else, until a switch is touched or the mode is closed.
function HUD.Only()
	return Show.only == true
end

---------------------------------------------------------------------------
-- The names, laid together
---------------------------------------------------------------------------
-- Every piece that is up carries its name in its middle, centred both ways, on its fade or its card. Above it
-- (below, at the top of the screen) only when the piece is narrower or shorter than its name, on a dark chip. No
-- name is cut and none touches another: where two would, the smaller piece's goes above. One with no room at all
-- waits for the mouse, on the chip. The picked piece has no name: its panel names it. One in hand has the chip
-- above it, with where it stands or its size.
-- A name's place one way, on the screen: its left and bottom. Nil where that way has no room.
function Plate.At(o, way, wide, tall, sw, sh)
	local x = math.max(0, math.min(o.l + o.w / 2 - wide / 2, sw - wide))
	local off = Plate.GAP + (o.out or 0) + LINE.WIDE + LINE.EDGE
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

-- Whether a name there would touch one laid so far (a gap apart counts as touching).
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

-- (It hangs from its piece, so it keeps its place while the piece is moved or sized.)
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

-- The level a name stands at: over its piece's outline.
function Plate.Level(o)
	return math.max(Plate.LEVEL, (o.frame.baseLevel or 0) + RAISE + 1)
end

-- A piece's outline was stood anew over what it draws: its name keeps its place and stands over it again. Nobody
-- else's name is laid.
function Plate.Restand(box)
	local o = box.mover and box.mover.overlay
	if not (o and o.plate and o.way) then return end
	local p = o.plate
	Plate.Put(p, o, o.way, p.x, p.y, p.wide, p.tall, Plate.Level(o))
end

-- The biggest first: where two names would touch, the smaller piece's is the one that moves.
function Plate.Before(a, b)
	local aa, ba = a.w * a.h, b.w * b.h
	if aa ~= ba then return aa > ba end
	return Plate.order[a] < Plate.order[b]
end

-- The chip: the name of the piece in hand with where it stands, and of the one under the mouse whose name had no
-- room. One chip, in the look, over every name.
-- The chip the piece in hand says its name on, made once, hidden until it is wanted.
function Plate.MakeChip()
	local chip = Plate.chip
	if chip then return chip end
	chip = CreateFrame("Frame", nil, Plate.layer)
	Plate.chip = chip
	chip:Hide()
	-- (What it is told as it comes up stands from the start: Plate.Chip and Plate.Put.)
	chip.up, chip.fits, chip.words, chip.said, chip.px, chip.py = false, false, false, false, false, false
	chip.strata, chip.level, chip.wide, chip.tall, chip.way, chip.to, chip.dx, chip.dy = false, false, false, false, false, false, false, false
	UI.Panel(chip, { looks = true, brackets = false, line = false })
	chip.name = UI.Text(chip, "", Plate.SIZE, true, UI.colors.head)
	chip.name:SetWordWrap(false)
	chip.name:SetPoint("TOP", 0, -Plate.CHIP.top)
	chip.more = UI.Text(chip, "", UI.TYPE.note, false, UI.colors.dim)
	chip.more:SetWordWrap(false)
	chip.more:SetPoint("TOP", chip.name, "BOTTOM", 0, -2)
	return chip
end

function Plate.Chip(o, words, more, above)
	local chip = Plate.chip
	if not o then
		if chip and chip.up then
			chip.up = false
			chip:Hide()
		end
		Plate.chipOn = nil
		return
	end
	if not chip then chip = Plate.MakeChip() end
	if chip.words ~= words or chip.said ~= more or not chip.fits then
		chip.name:SetText(words)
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
-- (level: over the picked piece and its handles.)
Plate.CHIP = { pad = 10, top = 5, one = 24, two = 40, level = 9600,
	soon = 0.1 }   -- seconds after Edit Mode first opens that it is made

-- Where a piece stands, in plain words.
function Plate.Where(box)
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

Plate.GROUP = { tag = math.floor(Plate.SIZE * 0.75 + 0.5), longest = 8, reach = 32, seam = 2, inset = 8, rest = 0.55 }

function Plate.Tag(box)
	if box.tag ~= nil then return box.tag or "" end
	local title = box.title or ""
	if box.tagFor == title then return box.tagCache end
	local tag = title:match("^Bar (%d+)$") or title:match("^Action Bar (%d+)$")
	if not tag then
		tag = (#title <= Plate.GROUP.longest and not title:find(" ", 1, true)) and title or ""
	end
	box.tagFor, box.tagCache = title, tag
	return tag
end

-- The piece a docked piece's group hangs from: up its docks, never past the piece in hand (taken out of its group).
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

-- A piece's name in Edit Mode. A docked piece at rest wears its tag (o.tagged), "" where it has none; under the mouse
-- or picked, its whole name. Its host keeps its own.
function Plate.Named(o)
	local box = o.box
	o.tagged = nil
	local docked = box and box ~= dragging and box.dockedOn and DockSide(box) and Host(box)
	if not docked or o.state == "hover" or o.state == "picked" then return o.said end
	o.tagged = true
	return Plate.Tag(box)
end

-- The textures a piece adds to its group's line: one strip a visible run of an edge, each with its dark edge.
function Plate.Strip(o, i)
	local segs = o.segs
	if not segs then
		segs = {}
		o.segs = segs
	end
	local s = segs[i]
	if not s then
		s = { line = o.frame:CreateTexture(nil, "BORDER"), dark = o.frame:CreateTexture(nil, "BORDER", nil, -1) }
		Theme.Paint(s.dark, 0, 0, 0, LINE.EDGE_A)
		segs[i] = s
	end
	return s
end

-- The runs of [a, b] that no other piece of the group covers, across a line at `at` (`flat`: a line along x).
Plate.cut = { n = 0 }
function Plate.Runs(a, b, at, flat, own, group)
	local n = 0
	local spans = Plate.cut
	for _, q in ipairs(group) do
		if q ~= own then
			local lo, hi, across1, across2
			if flat then lo, hi, across1, across2 = q.gl, q.gr, q.gb, q.gt else lo, hi, across1, across2 = q.gb, q.gt, q.gl, q.gr end
			if at > across1 and at < across2 and hi > a and lo < b then
				n = n + 1
				spans[2 * n - 1], spans[2 * n] = math.max(a, lo), math.min(b, hi)
			end
		end
	end
	-- (Sorted by start: a handful at most.)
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

-- One run of the group's line (x1, y1 to x2, y2 in UIParent units), in the piece's own units off its corner; its
-- dark edge a pixel wider all round.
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

-- Each group's one line, its tags' room and its seams, laid as Edit Mode opens and whenever a dock or a piece
-- changes: never in a step of a drag (the pieces of a group move as one).
Plate.groups = { byRoot = {}, roots = {}, pool = {} }   -- (pool: the lists, kept from lay to lay)
function Plate.Groups()
	local byRoot, roots, pool, cut = Plate.groups.byRoot, Plate.groups.roots, Plate.groups.pool, Plate.cut
	for i = #roots, 1, -1 do
		local list = byRoot[roots[i]]
		for k = #list, 1, -1 do list[k] = nil end
		byRoot[roots[i]] = nil
		roots[i] = nil
	end
	for _, o in ipairs(Plate.all) do
		o.group = nil
		local box = o.box
		if box and o.laid and not o.hidden then
			local root = Plate.Root(box)
			local list = byRoot[root]
			if not list then
				local n = #roots + 1
				list = pool[n] or {}
				pool[n] = list
				byRoot[root] = list
				roots[n] = root
			end
			list[#list + 1] = o
		end
	end
	local W = LINE.WIDE
	for _, root in ipairs(roots) do
		local list = byRoot[root]
		local grouped = #list > 1
		-- (Two pieces of a group further apart than a lone line's margin share one line half way between them.)
		local e = LINE.OFF
		if grouped then
			for _, o in ipairs(list) do
				local box = o.box
				local host = box ~= root and Host(box)
				local ho = host and host.mover and host.mover.overlay
				if ho and ho.laid then
					local side, gap = box.dockedOn, 0
					if side == "BOTTOM" then gap = ho.b - (o.b + o.h)
					elseif side == "TOP" then gap = o.b - (ho.b + ho.h)
					elseif side == "LEFT" then gap = ho.l - (o.l + o.w)
					elseif side == "RIGHT" then gap = o.l - (ho.l + ho.w) end
					if gap > 0 and gap <= Plate.GROUP.reach then e = math.max(e, gap / 2 + 1) end
				end
			end
		end
		-- (The group's bounds: a lone piece has none.)
		local E = e + W
		for _, o in ipairs(list) do
			o.group = grouped and list or nil
			if grouped then o.gl, o.gb, o.gr, o.gt = o.l - E, o.b - E, o.l + o.w + E, o.b + o.h + E end
		end
		for _, o in ipairs(list) do
			local runs = 0
			if grouped then
				local to = o.over or o.frame
				local s = o.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
				if issecretvalue(s) or not s or s <= 0 then s = 1 end
				-- Top and bottom along x, left and right along y: each less what another piece of the group covers.
				for side = 1, 4 do
					local flat = side <= 2
					local at = side == 1 and o.gt or side == 2 and o.gb or side == 3 and o.gl or o.gr
					local a, b = flat and o.gl or o.gb, flat and o.gr or o.gt
					local mid = side == 1 and at - W / 2 or side == 2 and at + W / 2 or side == 3 and at + W / 2 or at - W / 2
					local n = Plate.Runs(a, b, mid, flat, o, list)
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
				Plate.Seam(o, root, s, to)
			else
				o.seamOn = nil
			end
			-- (A lone piece that was lone already keeps its paint. A lone piece keeps no runs: nil is none.)
			local same = not grouped and not o.grouped
			o.runs = runs > 0 and runs or nil
			o.grouped = grouped or nil
			if not same then Plate.Paint(o) end
		end
	end
	-- Pieces in no group now: their own line again.
	for _, o in ipairs(Plate.all) do
		if not o.group and o.grouped then
			o.grouped, o.runs, o.seamOn = nil, nil, nil
			Plate.Paint(o)
		end
	end
end

-- The seam between a docked piece and its host: along what the two share, a little in from each end, in the gap.
function Plate.Seam(o, root, s, to)
	local box = o.box
	local host = box ~= root and Host(box)
	local ho = host and host.mover and host.mover.overlay
	o.seamOn = nil
	if not (ho and ho.laid) then return end
	local G, side = Plate.GROUP, box.dockedOn
	local x1, y1, x2, y2
	if side == "BOTTOM" or side == "TOP" then
		local lo, hi = math.max(o.l, ho.l) + G.inset, math.min(o.l + o.w, ho.l + ho.w) - G.inset
		local y = side == "BOTTOM" and (o.b + o.h + ho.b) / 2 or (o.b + ho.b + ho.h) / 2
		x1, y1, x2, y2 = lo, y - G.seam / 2, hi, y + G.seam / 2
	else
		local lo, hi = math.max(o.b, ho.b) + G.inset, math.min(o.b + o.h, ho.b + ho.h) - G.inset
		local x = side == "LEFT" and (o.l + o.w + ho.l) / 2 or (o.l + ho.l + ho.w) / 2
		x1, y1, x2, y2 = x - G.seam / 2, lo, x + G.seam / 2, hi
	end
	if x2 <= x1 or y2 <= y1 then return end
	if not o.seam then o.seam = o.frame:CreateTexture(nil, "BORDER", nil, 1) end
	local ox, oy, w, h = (x1 - o.l) / s, (y1 - o.b) / s, (x2 - x1) / s, (y2 - y1) / s
	if o.seamTo ~= to or o.seamOx ~= ox or o.seamOy ~= oy or o.seamW ~= w or o.seamH ~= h then
		o.seamTo, o.seamOx, o.seamOy, o.seamW, o.seamH = to, ox, oy, w, h
		local t = o.seam
		t:ClearAllPoints()
		t:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", ox, oy)
		t:SetSize(w, h)
	end
	o.seamOn = true
end

-- Whether a name or a tab at x, y, w, h (UIParent units) lies clear of Edit Mode's rail and of every piece's outline
-- but `own`'s. Read from where the names were last laid.
function Plate.Free(x, y, w, h, own)
	local reach = LINE.OFF + LINE.WIDE + LINE.EDGE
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

-- A piece's line as its group has it: its own ring alone, or the group's runs (and its own ring under the mouse).
function Plate.Paint(o)
	local on = not o.hidden and not o.aside and not o.bare
	local grouped = o.grouped
	local own = on and (not grouped or o.state == "hover")
	for i = 1, 4 do
		o.lines[i]:SetShown(own)
		if o.darks[i] then o.darks[i]:SetShown(own) end
	end
	local runs, segs = o.runs or 0, o.segs
	if segs then
		local off = o.off == true
		for i = 1, #segs do
			local seg = segs[i]
			local up = on and grouped and i <= runs or false
			if seg.up ~= up then
				seg.up = up
				seg.line:SetShown(up)
				seg.dark:SetShown(up)
			end
			if up and seg.off ~= off then
				seg.off = off
				Theme.Paint(seg.line, off and UI.colors.dim or UI.colors.hot)
			end
		end
	end
	if o.seam then
		local up = on and grouped and o.seamOn or false
		if o.seamUp ~= up then
			o.seamUp = up
			o.seam:SetShown(up)
		end
		if up then
			local hot = o.state == "hover"
			if o.seamHot ~= hot then
				o.seamHot = hot
				Theme.Paint(o.seam, Theme.Accent, hot and 1 or Plate.GROUP.rest)
			end
		end
	end
end

-- The piece in hand moved, or took a step of a handle's drag: its tab says where it stands or how big it is now
-- beside its name, its frame is on whole pixels again, and it is measured again. Nobody else's name is laid.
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

-- The names the picked piece's frame lies over are hidden for the pick, and back as it is let go.
function Plate.Under()
	local at = Plate.at
	for i = 1, #at do
		local o = at[i]
		local under = (o.box ~= Focus.box and Focus.Covers(o.plate.x, o.plate.y, o.plate.wide, o.plate.tall)) or nil
		if o.under ~= under then
			o.under = under
			Plate.Shown(o, o.way ~= nil and o.state ~= "picked" and not o.aside and not under)
		end
	end
end

-- A piece sized by one of its handles says its size on the chip over it, in plain words (Grip.lua); nil as it is
-- let go. False where the piece has no outline up: its size is said some other way.
function HUD.SaySize(box, words)
	local m = box and box.mover
	if words and not (unlocked and m and m:IsShown() and m.overlay) then return false end
	local was = Plate.sizing
	Plate.sizing, Plate.sized = words and box or nil, words
	-- (Its sample is up while it is sized.)
	if was ~= Plate.sizing then
		if was then Show.Follow(was) end
		if Plate.sizing then Show.Follow(Plate.sizing) end
		Plate.Dirty()
	elseif Plate.sizing then
		Plate.Hand(box)   -- (the same piece, a step on: its chip alone)
	end
	return true
end

-- Every name up, each in its piece's middle and clear of the others.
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
		o.laid = up
		local named = up and Plate.Named(o)
		-- (A docked piece with no short name has none at rest: it is named under the mouse, and its name is made
		-- only then.)
		if up and named ~= "" then
			o:Named()
			-- Compact dimmed badge style only for abbreviated tags (e.g. "2" for "Bar 2"); peer pieces showing
			-- their full name (e.g. "Debuffs", "Notifications") match the standard label typography.
			local compact = (o.tagged and named ~= o.said) and true or false
			if o.tagFont ~= compact then
				o.tagFont = compact
				o.label:SetFontObject(UI.TitleFont(compact and Plate.GROUP.tag or Plate.SIZE))
				Theme.Ink(o.label, compact and UI.colors.dim or UI.colors.text)
			end
			if o.plate.said ~= named then
				o.plate.said = named
				o.label:SetText(named)
			end
			n = n + 1
			items[n] = o
			local wide = o.label:GetStringWidth()
			if not wide or issecretvalue(wide) then wide = 40 end
			wide = math.ceil(wide)
			-- (In its piece: the words and a little room. Off it: the chip they stand on.)
			o.fits = wide + 2 * Plate.FIT
		else
			o.way = nil
			Plate.Shown(o, false)
		end
	end
	for i = #items, n + 1, -1 do items[i] = nil end
	Plate.Groups()
	-- The piece in hand says where it stands or its size beside its name, on its tab (one that is not the picked
	-- piece: on the chip above it).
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
	-- (While it is in hand nobody else's name is touched: they are laid once it is let go.)
	if tabbed then
		Measure.Lay()
		return
	end
	table.sort(items, Plate.Before)
	local at, laid = Plate.at, 0
	local chip = Plate.chipOn and Plate.chip
	for i = 1, n do
		local o = items[i]
		-- In its middle, unless the piece is narrower or shorter than its name.
		local first = (o.fits <= o.w and Plate.SIZE <= o.h) and 1 or 2
		local way, x, y, wide, tall
		for c = first, 3 do
			local tw, tt = o.fits + 2 * (Plate.BACK.x - Plate.FIT), Plate.TALL + 2 * Plate.BACK.y
			if c == 1 then tw, tt = o.fits, math.min(Plate.TALL, o.h) end
			local tx, ty = Plate.At(o, Plate.WAYS[c], tw, tt, sw, sh)
			-- (Off its piece only where it covers no other piece: never over another's outline.)
			if tx and not Plate.Touches(tx, ty, tw, tt, laid) and (c == 1 or Plate.Free(tx, ty, tw, tt, o.box)) then
				way, x, y, wide, tall = Plate.WAYS[c], tx, ty, tw, tt
				break
			end
		end
		-- (Not under the chip of the piece in hand.)
		if way and chip and x < chip.px + chip.wide and chip.px < x + wide and y < chip.py + chip.tall and chip.py < y + tall then
			way = nil
		end
		if way then
			laid = laid + 1
			at[laid] = o
			o.plate.x, o.plate.y = x, y
			Plate.Put(o.plate, o, way, x, y, wide, tall, Plate.Level(o))
			local back = way ~= "CENTER"
			if o.plate.backed ~= back then
				o.plate.backed = back
				if back and not o.plate.back then
					local tex = o.plate:CreateTexture(nil, "BACKGROUND")
					tex:SetAllPoints()
					Theme.Paint(tex, UI.colors.bg, Plate.BACK.a)
					o.plate.back = tex
				end
				if o.plate.back then o.plate.back:SetShown(back) end
			end
		end
		o.way = way
		-- (A picked piece keeps its name's place and shows none there: nobody's name moves as it is picked or let go.
		-- A name the picked piece's frame lies over is hidden for the pick.)
		o.under = (way ~= nil and o.box ~= Focus.box and Focus.Covers(x, y, wide, tall)) or nil
		Plate.Shown(o, way ~= nil and o.state ~= "picked" and not o.aside and not o.under)
	end
	for i = #at, laid + 1, -1 do at[i] = nil end
	-- (A name with no room waits for the mouse.)
	if not hand and hot and not hot.way and hot.state == "hover" then Plate.Chip(hot, hot.said) end
	Measure.Lay()
end
-- Laid the frame after something says the screen changed, and rests till the next. While a piece is in hand they
-- are laid once, as it is taken (its chip or tab comes up), and then not till it is let go of: Plate.Hand keeps its
-- own words where they are meanwhile.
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

-- An addon may seat or size its piece without a word: while you arrange, each name's piece is looked at now and
-- then (Look, below), and the names are laid again only if one stands otherwise than it was laid.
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
	"SHY_HUD_BARE", "SHY_HUD_GROUPS" }) do
	Shy:On(event, Plate.Dirty)
end
-- (A step of a handle's drag moves that piece's chip and measures. The names are laid once it is let go.)
Shy:On("SHY_HUD_SIZING", function(box) Plate.Hand(box) end)

-- A piece's name as it stands: whether it is up, where ("CENTER", "ABOVE" or "BELOW" its piece), its left, bottom
-- and width, its words' width, and whether it is on the chip.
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

-- Every name up at rest, the game's own highlights among them: { words, left, bottom, width, tall, wide (its words'
-- width), where, midX, midY (its piece's middle), box, on (what it stands on: "fade", "card" or "chip"), ink (its
-- strength) }.
function HUD.Plates()
	Plate.Lay()
	local list = {}
	for _, o in ipairs(Plate.at) do
		local _, _, _, ink = o.label:GetTextColor()
		if o.state ~= "picked" and not o.aside and not o.under then list[#list + 1] = { words = o.label:GetText(), left = o.plate.x, bottom = o.plate.y, width = o.plate.wide, tall = o.plate.tall,
			wide = o.label:GetStringWidth(), where = o.way, midX = o.l + o.w / 2, midY = o.b + o.h / 2, box = o.box,
			on = o.way ~= "CENTER" and "chip" or (o:Empty() and "card" or "fade"), ink = ink } end
	end
	return list
end

-- What lies over a piece under its name: "card" for an empty place, else its fade's strength (0 while it is
-- picked). Nil: it isn't up. And the piece's window as its line runs round it: left, bottom, width, height.
function HUD.Shade(box)
	local m = box.mover
	local o = m and m.overlay
	if not (o and o.face and m:IsShown()) then return nil end
	return o.shade, Rect(m)
end

-- The chip as it stands: its words, the line under them, where and its rect. Nil: none up.
function HUD.Chip()
	Plate.Lay()
	local chip = Plate.chipOn and Plate.chip
	if not chip then return nil end
	return { words = chip.words, more = chip.said, where = chip.way, left = chip.px, bottom = chip.py, width = chip.wide,
		tall = chip.tall, box = Plate.chipOn.box }
end

---------------------------------------------------------------------------
-- Measuring
---------------------------------------------------------------------------
-- The picked piece, and the one in hand, measured against the screen: a line to the nearest piece on each side it
-- lines up with and to the screen's edge it holds, each with its gap as a number; the screen's middle, faint, when
-- the piece is centred on it. (The line a piece in hand is about to land on is the guides': full strength.)
--   NEAR, EDGE, MID: the lines' strengths. LEAST: a gap smaller than this has no line. IN: how far in from the
--   screen's edge that gap's number stands.
Measure.NEAR, Measure.EDGE, Measure.MID, Measure.LEAST, Measure.IN = 0.7, 0.4, 0.22, 1, 22
Measure.PILL = { tall = 14, pad = 5, size = UI.TYPE.small }
Measure.lines, Measure.pills, Measure.used, Measure.said = {}, {}, 0, 0
Measure.layer = CreateFrame("Frame", nil, UIParent)
Measure.layer:SetAllPoints()
Measure.layer:SetFrameStrata("HIGH")
Measure.layer:SetFrameLevel(Plate.LEVEL - 10)
Measure.layer:Hide()

-- A line from (x, y), `long` across or up.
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

-- A gap's number, its middle at (x, y).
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

-- Who is measured now: the piece in hand, else the picked one.
function Measure.Lay()
	local box = unlocked and not HUD.bare and (dragging or selected) or nil
	local l, b, w, h
	if box and box.mover and box.mover:IsShown() then l, b, w, h = Rect(Face(box)) end
	Measure.used, Measure.said, Measure.mid = 0, 0, false
	if l and w > 0 and h > 0 then
		local r, t = l + w, b + h
		local sw, sh = Hand.sw, Hand.sh
		if not Hand.held then sw, sh = UIParent:GetWidth(), UIParent:GetHeight() end
		local cx, cy = l + w / 2, b + h / 2
		-- The nearest piece on each side, of those it lines up with: its gap, and the middle of what they share.
		local gl, gr, gb, gt, al, ar, ab, at
		-- (In hand, the others as they were taken: nothing else moves meanwhile.)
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
		-- The screen's edge it holds, each way.
		-- (As HUD.Stands has it, from what is read already.)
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
		-- Centred on the screen's middle: that line, faint.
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

-- What is measured now: { lines (how many), mid (the screen's middle line is up), gaps = { side = gap } }: side is
-- "LEFT", "RIGHT", "TOP", "BOTTOM" for the nearest piece there, "SCREEN_LEFT"... for the screen's edge.
function HUD.Measured()
	Measure.Lay()
	local gaps = {}
	for i = 1, Measure.said do gaps[Measure.pills[i].side] = Measure.pills[i].gap end
	return { lines = Measure.used, mid = Measure.mid, gaps = gaps }
end

-- Opens or closes the movers; `along` while Edit Mode is open (no grid or toolbar of our own).
local function Unlock(on, along)
	-- (Entries from before take their edge first: what opens is what Revert goes back to.)
	if on and not unlocked then Edge.Sweep() end
	unlocked, alongside = on, on and along or false
	if not on then Edge.Later() end
	StopDrag()
	-- (Closing is said before anything is put away: a piece that keeps secure buttons in its box for the mode takes
	-- them out while the box still stands. A fight closes the mode from inside the event that starts it.)
	if not on then
		Shy:Fire("SHY_HUD_CLOSING")
		Select(nil)
		Focus.Wait(nil)
		Focus.clicked = nil
	end
	-- Edit Mode draws its own grid: alongside it the screen is only dimmed.
	overlay:SetShown(on)
	toolbar:SetShown(on and not along)
	watch:SetShown(on)
	watch.flash = nil
	-- (The lines come up softly: LINE.FADE.)
	watch.fade = on and 0 or nil
	watch.Fade(on and 0 or 1)
	if on then watch.run:Wake() end
	-- (The grid a pickup shows, made in the turns after it opens.)
	if on and not along and Shy.Grid and Shy.Grid.Warm then Shy.Grid.Warm() end
	-- (So is the chip a piece in hand wears, once: after the frame that lays every name.)
	if on and not Plate.chip and not Plate.chipSoon then
		Plate.chipSoon = true
		C_Timer.After(Plate.CHIP.soon, function()
			-- (Shut again already: made the next time it is open, or as a piece is taken up.)
			Plate.chipSoon = nil
			if not unlocked then return end
			Plate.MakeChip()
			-- (And what a carry notes of every other piece: one kept entry each.)
			for i = #Hand.others + 1, #boxes do Hand.others[i] = Hand.Entry() end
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
	-- (The samples first, either way: whoever hears the mode change measures the screen as it now stands.)
	Samples.Look()
	ShowMovers()
	-- (Opened, the names are laid the next frame. Closed, every name and chip is put away now.)
	if on then Plate.Dirty() else Plate.Lay() end
	HUD.keys:SetShown(on)
	Shy:Fire("SHY_HUD_LAYOUT", on)
	if on and not along then Bar.Look() end   -- after every box is out
end

function HUD.Switched(box)
	Shy:Fire("SHY_SWITCH", box.id)
end

-- A switch's setting changed, wherever it was changed (its panel, its addon's options): the piece's look follows.
-- `id` nil: every switched piece looks again.
Shy:On("SHY_SWITCH", function(id)
	for _, box in ipairs(boxes) do
		if box.switch and (id == nil or box.id == id) then
			Look(box)
			-- (Switched on while you arrange: its example comes with it.)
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
	if on and EditModeManagerFrame:IsEditModeActive() then return end   -- open alongside it already
	on = on and true or false
	if on == unlocked and not alongside then return end   -- (as it is already: nothing to say)
	if on and SettingsPanel:IsShown() then SettingsPanel:Close(true) end
	Unlock(on, false)
end

-- Windows keep their saved positions.
function HUD.ResetAll()
	local kept = {}
	for _, box in ipairs(boxes) do
		if box.window then kept[box.id] = Saved(box) end
	end
	-- In place: the table is the active layout's (Editor.lua).
	wipe(core.db.hud)
	for id, saved in pairs(kept) do core.db.hud[id] = saved end
	for _, box in ipairs(boxes) do
		HUD.Apply(box)
		if box.mover then Look(box) end
	end
	Changed(nil, "reset everything")
	Bar.Readout()
end

Bar.frame, Bar.bare = toolbar, true   -- (its buttons and rows: LayoutBar.lua)

-- The rail's own, each given by LayoutBar.lua: where it was dropped (Saved), its place (Place), what is on it
-- (Lay), and the picked piece read again (Readout: nothing to read until the rail is there).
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
-- This client sometimes never delivers the mouse-up to a dragged frame.
Bar.driver:SetScript("OnEvent", Bar.Drop)

-- Dragged by its own frame; a right-click returns it to where it stands by itself.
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

-- What a picked piece can be asked to do (PiecePanel.lua), and the boxes for a whole layout.
HUD.Act = {
	Scalable = Scalable, IsLocked = Held, SetScale = SetScale, ResetScale = ResetScale, Outline = Outline,
	Center = Center, Nudge = Nudge, Select = Select, Look = Look,
	Selected = function() return selected end,
	-- A click on the piece picked already goes to the one under it once the moment for a second click has passed:
	-- Waited passes that moment now, Once forgets the click before (the next is no double click).
	Waited = function()
		local w = Focus.waiter
		if w and w:IsShown() then w:GetScript("OnUpdate")(w, Focus.TWICE) end
	end,
	Once = function() Focus.clicked = nil end,
	-- A press that may yet become a drag: the mouse hasn't gone far enough.
	Pressed = function() return pending ~= nil end,
	-- Each outline stood over its piece again now (it is done in turns while you arrange).
	Over = function()
		for _, box in ipairs(boxes) do
			if box.mover and box.mover:IsShown() then Focus.Over(box, true) end
		end
		Focus.Nest(true)
	end,
	-- The scale a piece starts at: a game frame's at its home, ours as its addon gave it.
	Base = function(box) return box.foreign and (box.homeScale or 1) or box.givenScale or 1 end,
	-- For whoever sizes a piece by hand (Grip.lua).
	Rect = Rect, Place = Place, Remember = Remember, Keep = Keep, Reach = Reach, Busy = Busy, Active = Active, Face = Face,
	Rescale = Rescale, ResetSize = ResetSize,
	-- Where gliding pieces stand off their places (Glide.lua writes it, Rect reads it).
	Shifts = Hand.shift, Hand = Hand,
	-- Where a piece stands, in the words its tab says: for one in hand, the seat it would take, or why none.
	Where = function(box) return Plate.Where(box) end,
	-- A seat in reach waits to be tried: its clock runs each frame (Hand.Waited).
	Waiting = function() return Hand.wait:Awake() end,
	-- Docked beside its host: its place is the host's side (Grip.lua holds nothing still for it).
	Docked = function(box) return DockSide(box) ~= nil end,
	-- What a carry shows now: the seat's outline, and the host's side lit.
	Shown = function() return seat.up == true, join.up == true end,
	-- What a carry draws: the outline where the piece lands (left, bottom, width, height; nil: none), then the guide
	-- lines' places across and up (nil: none).
	Marks = function()
		local x, y = guideV.up and guideV.at or nil, guideH.up and guideH.at or nil
		if not seat.up then return nil, nil, nil, nil, x, y end
		return seat.ml, seat.mb, seat.mw, seat.mh, x, y
	end,
	-- The edge of a docked box that faces its host ("TOP" for one hung under it), nil while it is free.
	Facing = function(box)
		local side = DockSide(box) and (box.dockedOn or DockSide(box))
		return side and OTHER_SIDE[side] or nil
	end,
	-- Taken off its host where it stands, a place of its own (a handle pulling the edge that faces the host).
	-- A piece as wide as its host takes its own width back at once, its left edge kept.
	Undock = function(box)
		if not DockSide(box) then return end
		local own = not box.foreign and HUD.DockWide(box) and HUD.OwnWidth and HUD.OwnWidth(box)
		local left, bottom = Rect(box)
		Loosen(box)
		box.alongNow = nil
		if own then HUD.Resize(box, own, box:GetHeight()) end
		if left then Place(box, left, bottom) end
	end,
	-- A docked box sized by a handle: it stands where `left`, `bottom` put it along its host's side (the edge the
	-- handle doesn't move held still), off the edge it now keeps level, and grows away from the host as ever. `done`:
	-- the handle let go, that edge and offset kept.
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
			saved.x, saved.y, saved.top, saved.dock, saved.dockTo, saved.along = nil, nil, nil, nil, nil, nil
			Edge.Drop(saved)
		end
		Tidy(box)
		HUD.Apply(box)
		Look(box)
		Told.Moved(box)
	end,
	-- "SHY_HUD_MOVED" for a box whose place was changed here, said only if it stands otherwise than last said.
	Moved = Told.Moved,
	Menu = function(box, owner, row) OpenMenu(box, owner, box.menu, row) end,
	-- A box's drag handle (Grip.lua) pressed with the left button, as a frame given to HUD.Manage is, and let go.
	Press = Header.Take, LetGo = StopDrag,
	-- Every box placed again from core.db.hud (another layout's table, or one put back).
	ApplyAll = function()
		Told.ForgetAll()
		for _, box in ipairs(boxes) do
			HUD.Apply(box)
			if box.mover then Look(box) end
		end
		if HUD.Undo then HUD.Undo.Restart() end
		Bar.Readout()
	end,
	-- The movers looked at again (one came into or went out of what is being looked for), and whether a box's shows.
	Movers = ShowMovers,
	Showing = function(box) return box.mover ~= nil and MoverShown(box) end,
}

-- A piece lit, with a few words on it: the one a click would take (Match.lua). nil: none.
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

-- A piece looked for: it comes up whatever its group, and stays up while it is picked. Returns whether it shows.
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

-- Edit Mode opened on a piece: brought up whatever its group, picked with its panel beside it, and flashed twice so
-- the eye finds it. Opened by this call, nothing else comes up for it but the pieces of the screen: the groups
-- wait (HUD.Only). Open already, the piece joins what is up. A piece with no outline on the screen (a window, one carried by
-- another) is not picked: the mode opens alone.
function HUD.OpenAt(box, words)
	if type(box) == "string" then box = HUD.Find(box) end
	if not unlocked then
		-- (Before the pieces come up: the groups wait from the start.)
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
		-- Its first on the screen, else its first that can come up.
		for _, other in ipairs(boxes) do
			if not box and other.addon == addon and other.mover and MoverShown(other) then box = other end
		end
		for _, other in ipairs(boxes) do
			if not box and other.addon == addon and Show.Bring(other) then box = other end
		end
	end
	return HUD.OpenAt(box)
end

-- Whether an addon has a piece that is arranged with the rest. False only where every piece it has made is a
-- window or dragged by its own header: its Position row would open on nothing.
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

-- "Layout mode" buttons open Edit Mode, which ShySkin dresses as Shy's layout editor, through one
-- secure button laid over them while the mouse is on them: Edit Mode opened from addon code would
-- run tainted. The secure button is a child of UIParent placed by absolute coordinates, never
-- anchored or parented to the button (that would make a settings page protected), and is hidden in
-- combat; then the button's own click opens Shy's layout mode.
-- Edit Mode written from addon code (a layout applied live in setup, set up, or given back) runs tainted until the
-- next reload: opened, it fails (it may not clear your target, nor read a secret value). Whoever writes it says so,
-- and until the reload every way in of ours stands aside: "Layout mode" opens Shy's layout mode, and "Edit Mode"
-- (ours and the game menu's) reloads instead, saying why.
--   Shy.HUD.WroteEditMode()     a layout was applied from addon code
--   Shy.HUD.EditModeWritten()   whether one was, since the last reload
--   Shy.HUD.EditModeUsable()    Edit Mode can be opened as it should, now
-- Whose Edit Mode every way in of ours opens: ours, once this character is set up and unless its setting says the
-- game's ("Edit Mode" in the settings). Ours keeps what you change until you save it (Editor.lua's visit).
function HUD.Ours()
	return not Shy.Bare() and core.db ~= nil and core.db.editMode ~= "game"
end

HUD.RELOAD_FIRST = { "Reload first", "Trying layouts changed Edit Mode. It opens again after a reload." }
function HUD.WroteEditMode() HUD.written = true end
function HUD.EditModeWritten() return HUD.written == true end
function HUD.EditModeUsable()
	return not HUD.EditModeWritten() and EditModeManagerFrame:CanEnterEditMode() == true
end

-- Every layout of the game's that our code saves or switches to goes through these two. The game lays each of its
-- Edit Mode pieces out again inside the call (EDIT_MODE_LAYOUTS_UPDATED), so what it sets on them is set as ours.
-- The gamepad's bars keep their settings so (showHighlight, showButtonIcons): from then on, whenever a window or the
-- map or a chat line takes the pad or gives it back, the bars read them, and the game refuses their own interact
-- target as ours ("ShyCore is not allowed to call SetPreferredGamepadInteractTarget()"), until a reload. So in
-- gamepad mode each write asks for one. (Out of gamepad mode the bars aren't up. Going to gamepad mode reloads.)
-- So nothing writes a layout in gamepad mode that can do its job without: a piece you place there keeps its place
-- with ours (Theirs.lua), and the gamepad's own arrangements move only our pieces (PadScreen.lua).
--   Shy.HUD.SaveLayouts(info)       C_EditMode.SaveLayouts, from our code
--   Shy.HUD.SetActiveLayout(index)  C_EditMode.SetActiveLayout, from our code
--   Shy.HUD.Through(index)          the layout to go through on the way back to `index` (below)
--   Shy.HUD.PadHolds()              in gamepad mode: the game's pieces keep their places with ours, unwritten
HUD.PAD_RELOAD = "That changed the game's own layout. On a gamepad, a reload keeps your buttons working."
function HUD.PadHolds()
	local UI = Shy.UI
	return UI ~= nil and UI.PadOn ~= nil and UI.PadOn() == true
end
local function LaidByUs()
	if HUD.PadHolds() and Shy.Reload then Shy.Reload(HUD.PAD_RELOAD, nil, "hud: pad layouts") end
end
-- The game lays nothing out for a layout it is on already. Sent to another and straight back, it reads its layouts
-- again. The one gone through is one the game offers for the way you play now: its gamepad layout in gamepad mode,
-- its Modern or Classic with keys and mouse. (The game's own list never lets you onto a layout made for the other
-- way to play. On the gamepad's own layout there is no other of the game's to go through: Modern, as before.)
function HUD.Through(index)
	local pad = Enum.EditModePresetLayouts and Enum.EditModePresetLayouts.Gamepad
	if pad ~= nil and HUD.PadHolds() and index ~= pad + 1 then return pad + 1 end
	return index == 1 and 2 or 1
end
function HUD.SaveLayouts(info)
	C_EditMode.SaveLayouts(info)
	LaidByUs()
end
function HUD.SetActiveLayout(index)
	C_EditMode.SetActiveLayout(index)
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
	-- Hover and press are the button's under it, for its look (a button of ours: key.forward); a reload says why.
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
		-- (A button's own work before its reload: once, on whichever half of the click comes first. It asks for no
		-- reload panel meanwhile: this click is the reload. False from it and this click doesn't reload.)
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

-- The key over `button` while the mouse is on it: Edit Mode, or a reload (`reload`). `forward`: the button is ours,
-- and its hover and press show through.
local function Lay(button, reload, forward)
	local left, bottom, width, height = button:GetLeft(), button:GetBottom(), button:GetWidth(), button:GetHeight()
	if not left then return end
	local key, s = Key(), button:GetEffectiveScale() / UIParent:GetEffectiveScale()
	key.owner, key.reload, key.forward, key.before = button, reload, forward, nil
	-- (Armed again: a reload called off by its button's work stays off only for that click.)
	key:SetAttribute("type", "macro")
	key:SetAttribute("macrotext", reload and SLASH_RELOAD1 or SLASH_EDITMODE1)
	key:ClearAllPoints()
	key:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
	key:SetSize(width * s, height * s)
	key:Show()   -- (shown under the mouse: the game gives it the hover, and its tip)
end

-- reload: the button says Edit Mode, so while it can't open the click reloads. Else (Layout mode) its own click
-- opens Shy's layout mode then, as in a fight.
function HUD.EditModeKey(button, reload)
	local function Ready(self)
		-- (Edit Mode is ours: the button's own click opens it.)
		if InCombatLockdown() or HUD.Ours() then return end
		if HUD.EditModeUsable() then
			Lay(self, false, true)
		elseif reload and HUD.EditModeWritten() then   -- (shut for the game's own reasons, a pet battle: nothing to reload for)
			Lay(self, true, true)
		end
	end
	button:HookScript("OnEnter", Ready)
	HUD.PadKey(button, Ready)
end

-- With a gamepad there is no mouse to lay the key under: A on the button lays it and presses it, through the
-- footer's secure button. Where no key is laid, A is the button's own click.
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

-- A button of ours whose click should reload, while when() says so. No addon code may reload, so the key over it
-- does, in one click, its hover and press showing through. before(): the button's own work, run as it is pressed;
-- false from it (it couldn't, and said why) and nothing reloads. The key is the screen's, never the button's
-- window's: a secure child would make the window protected, and it couldn't close in a fight.
-- Its own click stays for when the key isn't laid (in a fight). A click that turns it into a reload ("Turn all off"
-- becoming "Reload") lays the key at once: the mouse is on it already, and entering won't come again.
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

-- The game menu's Edit Mode button while Edit Mode can't open: the key over it reloads. Its own hover and press stay
-- its own (the game's; never run from here).
function HUD.ReloadForEditMode(button)
	button:HookScript("OnEnter", function(self)
		-- (With our own Edit Mode the game's is never opened from here: nothing waits on a reload.)
		if InCombatLockdown() or not HUD.EditModeWritten() or HUD.Ours() then return end
		if self:GetText() ~= HUD_EDIT_MODE_MENU then return end
		Lay(self, true, false)
	end)
end

-- An "Edit Mode" button for an options page or window. reload: it says Edit Mode (HUD.EditModeKey).
function HUD.LayoutButton(parent, width, text, reload)
	local b = UI.Button(parent, text or "Edit Mode", width, function() HUD.SetUnlocked(true) end)
	HUD.EditModeKey(b, reload)
	return b
end

-- The keys, while the movers are out, beside Edit Mode too: arrow keys nudge the picked box (Shift: by half a grid
-- step), Esc leaves layout mode (Edit Mode's Esc is its own), and every other key passes through to the game. A tool
-- takes a key first by wrapping HUD.KeyDown(key) -> true when it is its own (undo, a match in hand).
local NUDGE = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local keys = CreateFrame("Frame", nil, UIParent)
keys:SetFrameStrata("FULLSCREEN_DIALOG")
keys:EnableKeyboard(true)
keys:Hide()
keys:SetScript("OnKeyDown", function(self, key)
	local step = NUDGE[key]
	if key == "ESCAPE" and dragging then
		-- (A piece in hand: Escape puts it back where it was taken from, and what moved for it glides back.)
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
		local by = IsShiftKeyDown() and GRID / 2 or 1
		Nudge(selected, step[1] * by, step[2] * by)
	else
		self:SetPropagateKeyboardInput(true)
	end
end)
HUD.keys = keys

-- The screen as it will look, for as long as a key is held (HUD.BARE: Alt): the dim, the strip, the grid, the
-- outlines and the samples go, and all come back as it is let go. Never with a piece in hand. Beside the game's
-- Edit Mode only ours goes. Says so on the bus ("SHY_HUD_BARE", on); HUD.IsBare().
HUD.BARE = { key = "ALT", LALT = true, RALT = true, says = "Hold Alt" }
function HUD.Bare(on)
	on = on and unlocked and not dragging and true or nil
	if HUD.bare == on then return end
	HUD.bare = on
	local out = unlocked and not on
	overlay:SetShown(out)
	toolbar:SetShown(out and not alongside)
	-- (What only arranging put up goes, and comes back.)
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

-- The key that opens and closes layout mode: a binding of the game's, named here (the game's Key Bindings list it
-- under the family's name). Pressed in a fight, it says once that layout mode opens when the fight ends, and does;
-- pressed again there, it calls that off. Nothing opens by itself that you didn't ask for, and what opens changes
-- nothing until you do.
HUD.TOGGLE = "CLICK ShyLayoutToggle:LeftButton"
BINDING_HEADER_SHYUI = B.FAMILY
_G["BINDING_NAME_" .. HUD.TOGGLE] = "Edit Mode"

function HUD.Toggle()
	if alongside then return end   -- Edit Mode has the screen, our pieces out beside it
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

-- Edit Mode: Shy's boxes can be moved while it is open.
EventRegistry:RegisterCallback("EditMode.Enter", function()
	if InCombatLockdown() then return end
	if unlocked then Unlock(false) end   -- layout mode closes as Edit Mode takes over
	Unlock(true, true)
end, HUD)
EventRegistry:RegisterCallback("EditMode.Exit", function()
	if alongside then Unlock(false) end
end, HUD)

-- The world map at full screen has the screen to itself: the game lays black behind it, low, and
-- everything else on the screen would stand on that black beside the map, or over the map where it is
-- higher. So every box goes (a secure one once no fight holds it) and comes back with the map made
-- small or closed; whoever draws something that isn't a box follows SHY_HUD_COVERED.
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
-- (The game's layouts as last read go stale here, as this file is the first of ours to hear it: Layouts.lua.)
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
		-- (The keys brought up for a carry go before the fight locks them.)
		if Hand.keyed then
			Hand.keyed = false
			if not unlocked then keys:Hide() end
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if Focus.late then
			for _, e in ipairs(Focus.late) do Focus.Put(e) end
			Focus.late = nil
		end
		-- (What waited for the fight's end glides to its place.)
		if next(waiting) then Hand.Glide(Hand.Flush) end
		-- (The key pressed in the fight, and not called off since.)
		if HUD.wanted then
			HUD.wanted = nil
			if not UnitIsDeadOrGhost("player") then HUD.SetUnlocked(true) end
		end
	end
end)
