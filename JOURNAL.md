# Journal

A dated record of work on this project. Newest entry first.

The changelog says *what changed*; this says *what happened and why* — decisions,
dead ends, surprises and open questions, so context survives between sessions.

---

## 2026-12-21 — Typing a tag

Two reports from tagging in the field, both on the Add tags dialog.

**A typed Other ID was refused.** With the tag type set to Other ID,
typing `32` left the form blocked by *Finish the typed tag*, in red. It
looked like a format rule from NLIS that shouldn't apply to Other ID. In
fact neither type checked the format: a number became a tag only once Enter
or a comma turned it into a chip. Anything still in the box held the form
back, so it couldn't be quietly dropped. That rule protected against a lost
tag, but it asked for a step nobody had told the user about. Now
`TagSelection` reads the box as it stands. If every part of it is a whole
number of the chosen type, it counts towards the button's label and the
head checks, and saving adds it the way Enter would. Only part of an NLIS
number still holds the form back, and without red, since the first digits
of a number are not a mistake. To read the box, the selection needs the tag
type, so the type moved from the field's state into `TagSelection`.

A typed number has not been looked up until it is added, so the form can't
tell yet whether it is recorded in another paddock. Saving adds it first,
then checks the blocker again, and stops if one appears. Looking a number
up on every keystroke was the alternative, but it would query for every
partial number.

**A tag number went into the note.** Empty, the tag field showed
*Other ID ▾* with its *Tags* label beside it, and read as the tag type's
menu. The Note box under it was the only one that looked like it took
text. The label now sits on the border, so a hint, *Type or scan a number*,
shows inside the box, with *For several, press Enter after each* beneath.
Add tags opens with the cursor in the field. If only the note is filled in,
the blocker says *Tag numbers go in Tags, not the note*. The fit beside
*Other ID* was checked by rendering both tag types at 400 wide with Roboto
loaded.

**Open.** The movement form's note gets no such pointer, because tags are
optional on an intake and a note on its own is ordinary there. Nobody has
yet watched someone use the new field.

---

## 2026-12-16 — Re-auditing the keys

With mob moves done, the session went back to its theme: the keyboard. A
scratch test walked Tab through every page at 1300 and 400 wide, printing
what took the focus and where it was. Each page could be reached, and
nothing needed a pointer. The drag and reorder on Templates have menu
equivalents, and a mob's drag on the map has *Move…*. But the order was
poor in the shell, and that was the main finding.

**Order.** Flutter's default policy sorts everything in a scope by reading
order, which puts the page before the rail, since it was built first.
Within a page it zigzags between side-by-side columns and panes, so Home
went card, card in the next column, back again. Once Settings had
scrolled, the sort started from whatever had scrolled furthest up, and the
tabs at its top were never reached again. `AdaptiveScaffold` now makes the
navigation, the bar and the page each a `FocusTraversalGroup`, ordered by
`FocusRegion`. `TrailBar` wears its own order, because a browser's bar
sits in a nested Scaffold, whose body Flutter builds before its bar. The
page is sorted by `TreeOrderTraversalPolicy`, the order its widgets were
built in. `WidgetOrderTraversalPolicy` was tried first, but it follows the
order focus nodes attached, so the floating button, built at once, came
before content that a stream filled a moment later.

**Scrolling.** In the browser, Tab coming round from the bar into the page
left the page where it was. Flutter scrolls a stop into view only the way
Tab is going, so the stop at the top of a page scrolled down stayed out of
sight. A request-focus callback on our groups didn't catch it, because the
wrap is made by the policy of a scope above the shell's. `RevealingTraversal`
wraps the Tab actions instead, and reveals wherever the focus lands, either
way.

**Smaller finds.**
- Home's map preview was two stops: flutter_map's own node and the link.
  The map now gets a node that can't take the focus.
- The `SearchPicker` arrow was an unnamed button. It is kept as a Tab stop,
  because the field opens its list only once typed in, so for the keys
  the arrow is the only way to see every choice. Our own arrow, named,
  replaces the menu's. In the browser that showed the focus jumping to
  *Clear* when a choice brought it in, because the Row reused the arrow's
  element. Both are keyed now.
- The phone's round action button showed its label on hover and long
  press, but not on focus.

Rating for the keyboard now: about 7/10. Everything is reachable, in a
sensible order, with a ring. Shortcuts for common actions are still
missing.

**Skip to content.** Added last. Probing it showed that it is worth less
than expected. On a fresh page the focus starts inside the page's own
route, so the first Tab already goes to the content. The rail comes first
only once Tab has gone round. The link sits first in `FocusRegion`, out of
sight until focused, and jumps to `firstStopIn` the page. That is the
first stop as built, leaving out pages whose tickers are off: a covered
route, or a destination's branch kept while another is open. go_router
only puts those offstage, so they still hold focusable nodes. While
probing, a semantics assertion
(`identical(childRenderObject, parentRenderObject)`) was thrown twice, as
Enter on a Home tile opened Properties. It was gone before any change
that could explain it, and wouldn't come back in four reruns. The `Focus`
around the page now carries no semantics, which is right anyway, but it
is not known to be the fix. If the assertion shows again, start there.

**Arrows in a menu.** Earlier in the session, a mob's menu opened with the
mouse didn't answer Up or Down in the browser. The cause wasn't the mouse.
Flutter's web shortcuts map the arrows to `ScrollIntent`, as a web page
scrolls, where every other target maps them to moving the focus. So no
popup menu, dropdown list or sheet answered them in the browser, however
it was opened. The widget tests run as Android, which is why they never
showed it. `appActions`, given to `MaterialApp.actions`, keeps Flutter's
actions but turns a vertical scroll into a focus move while the focus is
in a `PopupRoute` that isn't a dialog. Flutter's own route types for
menus are private, so that is as near as it can be named. A dialog's
arrows still scroll it. `test/app_actions_test.dart` gives MaterialApp
the browser's arrow shortcuts to test it, since `kIsWeb` can't be set in
a test.

---

## 2026-12-16 — Move… for each mob

Dragging a mob onto another paddock had no way in from the keys. Two
shapes were weighed: picking the mob up with Space and aiming the map's
crosshair at the destination, which mirrors the drag, or a *Move…* in a
menu on the mob that opens the form with everything but the destination
filled in. The menu was chosen: a fraction of the work, the same on the
paddock's page as on the map, and the form's paddock picker already
answers "where to" for a keyboard. Pick-up-and-aim stays possible later.

The paddock page's mob menu (*Mark ready to sell*, *Record death*, *Add
tags*) became `MobMenu`, with *Move…* first, and the map's mob lines
carry it too, compact, beside the count. The map details now watch the
paddock's tags, as its page does, so *Add tags* knows how many are
tagged. `showMoveMobDialog` takes its destination as optional for this.

Checked in Chrome: the menu sits at the end of each mob line in the side
panel; Tab into it and Enter on *Move…* opens the move, *Choose a
destination* above its buttons.

## 2026-12-16 — An intake from a paddock fills Into

Noticed while setting up the browser check: *Record movement* from a
paddock keeps it as *From paddock* whatever the kind, but an intake hides
that field and asked for *Into* from scratch. Now an intake takes the
form's paddock as *Into*, as ageing already took it as its destination,
both when switched to and when the form opens on it. A move still asks:
its destination can't be the paddock it leaves.

Main's CI after the release failed on Android only, with Maven Central
answering 429 *Too Many Requests* while Gradle fetched the Kotlin plugin.
The failed job was rerun.

## 2026-12-16 — Movements lost in the browser: drift 2.35.0

The intakes that vanished on reload while checking the mob drag weren't
the browser tool's doing. On the web, the database lives in drift's worker
as an in-memory file, copied to IndexedDB only when drift flushes, and
drift 2.35.0 flushed after a statement only when it ran outside a
transaction. A transaction's own `COMMIT` runs while drift still counts
the transaction open, so its writes waited for the next plain write to
carry them. `record` runs in a transaction, as do tag events,
`setBoundaries` and the template edits; creating a property or paddock is
a plain insert. So the paddocks survived and the intakes didn't, and
whether a movement lasted depended on what happened to be saved next and
whether the worker outlived the page: a reload sometimes keeps the shared
worker alive long enough for the new page to flush it.

drift 2.35.1 fixed it upstream (#3864). The constraint already allowed it;
only the lock held 2.35.0. Upgraded to 2.36.0, constraints raised so a
fresh resolve can't fall back, and `web/drift_worker.js` and
`web/sqlite3.wasm` replaced from the 2.36.0 release, since the fix is in
the worker, not the app. The regenerated code changed only where 2.36.0
fixed `withReferences` prefetching. Checked in Chrome with the tab closed
between recording and looking, which is what makes it reliable: on the old
build an intake was gone, on the new one it stayed. A port the browser had
served before kept its cached 2.35.0 worker through a hard reload, so the
new build was checked on one that fetched the new worker, per the server's
log.

The deployed site has had this since the web build began storing through
the worker. With no real users, nothing is known to be lost. Still open:
the web build runs drift's shared-worker IndexedDB mode because neither
the local server nor Vercel sends cross-origin isolation headers. With
them, drift can use OPFS instead, but they also restrict what the page
may load from other origins, so the map's tiles and place search would
need checking first. Not tried.

## 2026-12-16 — Dragging a mob onto another paddock

The richer version of moving stock from the map. Each mob line in a
paddock's details carries a drag handle; dropped on another drawn paddock
of the same property, it opens the movement form on a move with the mob,
both paddocks and the mob's whole head filled in. Nothing is locked, unlike
the death and ready-to-sell shortcuts: the head is a guess at intent, and
a drag to the wrong paddock should cost one field, not a cancelled form.
`showMoveMobDialog` gives the form a kind, a destination and a head for
that; the destination is only taken when the form opens on a move.

The map is one `DragTarget`, hit-testing the paddock under the pointer
with the same `_hitsAt` a tap uses, rather than a target per shape: the
shapes are painted polygons, not widgets. What the drop would choose goes
into `_lit`, the hover outline, and the card that follows the pointer
says *Move to …* or, off every paddock, where it can go. A drop there,
on its own paddock or on another property's opens nothing.

A mouse drags at once and a finger after a long press, two draggables
nested, each told which devices it takes. One immediate draggable would
have stolen every swipe meant to scroll the details. On a phone the sheet
covers most of the map at the height its mobs show, so it steps down to
its heading as the drag starts and back to where it was when the mob is
let go.

Checked in Chrome at desktop width with a mouse: the highlight, the card,
the filled form, and nothing on a drop off the paddocks. The phone frame
didn't take the browser tool's drags at all, so the phone layout rests on
the widget tests, touch and mouse. Keyboard users have *Record movement*;
the drag has no keyboard path of its own.

While setting up the test data, an intake recorded in the local web build
was missing after a reload, twice, while two other reloads kept theirs.
Both losses followed pages where the browser tool had dispatched
synthetic pointer events, so it may be an artefact of that, but the web
build stores through drift's shared IndexedDB worker here and on Vercel
(no cross-origin isolation headers), and that's worth ruling out properly.

## 2026-12-16 — Recording a movement from the map

The first of the plan's "Beyond 9" items. A paddock's details on the map
have *Record movement*, which opens the movement form with the paddock
filled in, the same call as its page's button. The plan named it *Move
stock*; it's labelled as everywhere else, since the form opens on the
default kind and records any of four. A property's details have none: the
form would only have its property filled in. Dragging a mob onto another
paddock is the richer version, still open.

Three buttons don't fit one row in the details. On a phone, *Open
paddock* and *Record movement* share the first and the draw button wraps
to a second, all inside the sheet's first stop; in the side panel each
takes a row. At 800 dp the first mob line now falls below the sheet's
first stop, so the test of a second tap opens the sheet fully wherever
the details are a sheet. If that grows crowded, *Redraw boundary* could
join *Remove boundary* in the details' menu once a paddock is drawn.

## 2026-12-16 — Rings on the phone's bar and the Settings tabs

A `NavigationBar` takes any widget as a destination, so each is a
`Ringed` around its `NavigationDestination`, ringed across its share of
the bar. A `TabBar` is the other way about: it wraps each tab in its own
ink, so the focused node is above the tab, not beneath it. `Ringed` takes
`fromAbove` for that, ringing while the focus is the node it sits in,
and each tab is padded so the ring clears its label. Material's own wash
still shows across the tab's width beneath it.

Then chips and segments. Chips take the ring from the theme, as buttons
do, and it's centred on the chip's edge: a chip's size allows for its
outline reaching 1 px in, and an outside ring, reaching none, made a
focused chip 2 px narrower. The search bar's pill chips already had
their own. A segmented button gives its segments a theme of its own,
without the buttons' ring, so each segment's label is `Ringed`
`fromAbove`, as a tab is. Dropdown fields take the focused border, as
text fields do.

A ring around a segment's label, in the middle of the segment, read as
marking the icon, not the segment. `fromAbove` now draws at the edge of
what has the focus, from the focused node's rect, rather than around its
child: a tab is ringed across its share of the bar, and a segment just
inside the outline, following its rounded ends. Nothing in a segment has
the outline's height, which is shorter than the segment's tap target and
centred in it, so the ring takes the height the segmented button gives
its outline, 40 px less the density's.

## 2026-12-16 — Focus rings on rows and cards

Rows and cards can't be ringed from the theme: neither `ListTile` nor
`InkWell` resolves its shape by state. `Ringed`, in `lib/shell/`, draws the
ring over what it wraps, and every row or card that takes a tap is
wrapped: list tiles and switch and checkbox tiles, the property and
paddock cards, Home's tiles, the map's legend, the export's choices, and
the wide layout's navigation. The bar along a phone's foot is Material's
own and keeps its highlight.

The first version rang on the row's `onFocusChange`, which a `ListTile`
reports for a button within it too, so a row with a menu stayed ringed
with its menu button. `Ringed` now puts a node of its own above the row
and rings only when the primary focus is directly beneath it, which the
row's own node is and a button in it isn't. It hears every change of
focus to know, which costs a comparison a row.

Then the rest. Inline links, on Activity and in the map's details, are
ringed outside their letters with `Ringed.link`, and so is Home's map
preview. The export's date fields look like text fields, so they show the
focus as one does, with the focused border, rather than a ring.
`OwnFocus`, split out of `Ringed`, says whether the focus is the field's
own; its clear button rings itself. Only the bar along a phone's foot,
Material's own, keeps its highlight.

Looking in Chrome, the preview's ring couldn't be found: in the dark theme
the primary is a light green, and the streets base is near white. A ring
over a picture now takes `halo`, a band of the surface's colour inside it,
so one of the two stands out against a light map or a dark one. The map's
own buttons sit on their own surface and don't need it.

## 2026-12-16 — Focus rings across the app

The ring the map's buttons got is now the theme's, for every icon, text,
filled, elevated and floating button, so the map's own `IconButtonTheme`
and the credit's rings went. An outlined button keeps Material's outline,
its focused one widened to the same 2 px. The floating button's shape
resolves per state to carry the ring, so `action_button_test` reads the
shape it draws rather than the one it was given.

The test helpers now build with `buildTheme`, as the app does, so a test
sees the buttons as a user does. Nothing else needed changing for it.

## 2026-12-16 — Rings on the map's buttons

Material's focus highlight on an icon button is a faint wash, which on the
map's controls couldn't be seen in a screenshot: following Tab by hand
needed a build that logged the focus. The controls now draw a ring in the
primary colour while one has the focus, through an `IconButtonTheme` over
them, so the Layers and Add buttons, built inside their menus' anchors, get
it too. The ring is `focusRing` in `lib/shell/`, which the map's credit
now uses as well. It shows whenever a button has the focus, not only in
keyboard highlight mode: on the desktop Flutter counts a mouse as that
mode anyway, and a click doesn't move the focus to a button.

Left as Material draws them: the panel's and the drawing banner's buttons,
which sit on plain surfaces, and the rest of the app. Rings there would be
the same theme on a wider scope, if the faintness proves a problem there.

## 2026-12-16 — The sheet's top and the map's credit from the keyboard

The last two pointer-only pieces the keyboard review found.

The narrow window's sheet is resized from its top, a `GestureDetector` that
dragged it and stepped it on a tap, which Tab passed over. It is now a
`FocusableActionDetector` as well: Enter or Space steps it as a tap does,
up through its stops and back to its heading from the top, and the up and
down arrows move it a stop either way and stop at the ends. The handle is
four pixels tall, too thin for a focus ring of its own, so a ring is drawn
around it with a little room. The drawing sheet is the same widget.

The tiles' credit was flutter_map's `ExpandableAttributionLayer`, whose
toggle is a `GestureDetector` too, with no way in from outside to make it
focusable: the builder it offers for wrapping the button doesn't pass the
toggle. The OpenStreetMap link was another `GestureDetector`. Both are now
`MapCredit`, in `map_tiles.dart`, which looks and behaves as the layer
did: open for its first six seconds whatever happens, then folded away by
a hand on the map, by flutter_map's own rule for which events count. Its
toggle is an `IconButton` and its link a `TextButton` merged with link
semantics, so a screen reader hears one link, and both draw a ring when
focused. On Home the preview's credit is reachable the same way.

That closes the keyboard review's list.

Trying it by hand in Chrome turned up two more things. Stepping to a C-shaped
property with ] put its polylabel under the crosshair at the zoom that fits
its bounds, so half the C was off screen; it now zooms out until the whole
shape is in sight around that point. On a phone it aimed before the sheet
came up, since the sheet shows only once something is chosen, which left
most of the C under it; it aims once the sheet is there.

And starting to draw a new property threw the camera back to where the page
had opened, all of Australia on an empty farm. The map is made anew when
drawing or measuring starts and ends, since its wrapper changes, and a new
flutter_map applies its `initialCameraFit` the first time it is given a size.
Drawing adds the banner above it, a new size, so the fit ran; measuring adds
none, so it escaped. Keeping the map instead, with the wrapper always there,
broke every tap while drawing: flutter_map's tap detector loses taps once its
double-tap delay changes under it, and that delay changes with whether double
tap zooms, which drawing turns off. So the map is made anew on purpose,
keyed by whether it is editing, and each one after the first opens on the
camera the last left, or, when the same change chose something to go to (a
new paddock goes to its property), fits that itself at its real size. A fit
started before then would go by the taller map, and the banner would hide
its foot. The credit is told what is left of its six seconds, so a new map
doesn't open it again.

By hand, in a focus-logging build: Tab runs from the search through the
map's controls to the credit's button, its link when open, the sheet's top
on a phone, then the panel; Enter opens the credit; Space and the arrows
move the sheet, its ring showing throughout. Before this, starting a new
property on an empty farm went to the whole of Australia; now it stays.

## 2026-12-16 — Choosing a shape from the keyboard

The keyboard could reach the map, pan and zoom it, and draw on it, but not
choose what was on it: only the panel's lists and the place finder could.
Asked how, the user chose keys at the crosshair over a Tab stop for each
shape, for the reason corners aren't Tab stops: a farm with forty paddocks
would put forty stops between the map and its buttons.

So the crosshair now shows whenever the keys have the map, not only while
drawing. Space or Enter chooses what is under it through `_tapping`, the
rule a click follows, so the keys and the mouse can't drift apart: property
first, then the paddock in it, and on a chosen paddock its property again.
What is under the crosshair is hit-tested in screen space, as flutter_map
tests a tap. [ and ] walk every drawn shape, each property then its
paddocks, which matches the [ and ] that step through corners while drawing.
Each is brought to the zoom a choice from the panel would give it, with
its polylabel under the crosshair rather than the middle of its bounds,
which for an L- or C-shaped paddock is outside it, and Space there would
then choose something else.

The hover card now follows the crosshair too, with *Press Space to choose*,
which settles the review's "hover card for the keyboard": it is lit and
described before it is chosen, as it is for a mouse.

Showing the card all the time from the keys turned up a slow spot that a
mouse could hit too. When a property's label is off screen, the card finds
a place inside what is seen of the property with polylabel on screen
pixels, at flutter_map's default precision of 0.0001, which is meant for
degrees. Each frame of a glide took about a second. It works to a pixel
now. A mouse resting on a property while zoomed in would have stuttered
the same way.

Not tried by hand in a browser yet, only in widget tests, at 360 and
1300 dp.

## 2026-12-16 — Areas with their thousands grouped

Areas printed as `369900.3 ha`, a size a large station reaches.
`AreaUnit.format`, the one place an area is written for show, now groups
the thousands with commas, as Home already did its head counts. Since an
area is now shown as `1,000.0`, the one field an area is typed into (a new
paddock's) drops commas before reading it, or a figure copied from the
screen would be silently left out. The export still writes plain numbers,
for a spreadsheet to read.

The map's legend, coloured by head, printed its steps as `1001 to 2000`
too. It now uses Home's `figure`, which moved to `lib/shell/figure.dart`:
Home imports the map, so the map borrowing from Home would have made the
two import each other. The rest of the map's head counts followed: its
labels, the details panel and hover card, and the place finder.

## 2026-12-15 — Drawing from a keyboard, by hand

Keyboard drawing has now been tried by hand in Chrome, a profile web build
driven through the Claude in Chrome extension, on a wide window and at phone
width in a 420 px frame. A property, a paddock inside it and a measurement were
all made from the keyboard, and everything behaved as the tests say.

The one real fault was older than the work: on a wide window, with something
chosen, Tab zig-zagged between the map's controls and the panel's buttons.
Flutter's reading order goes row by row across siblings, and nothing grouped
the controls apart from the panel. The map's column (banner, map and controls)
is now a `FocusTraversalGroup` beside the panel. Grouping the controls alone
put the banner's Cancel and Save between the map and its controls while
drawing; grouping the whole column fixes both. Two tests walk the Tab cycle,
with a property chosen and while drawing.

The extension sends Shift and Ctrl as flags on a key, not as key presses of
their own, and Flutter tracks modifiers from the presses. Shift+Tab,
Shift+arrow and Ctrl+Z therefore reach the app as plain Tab, arrow and Z, and
couldn't be tried by hand; the widget tests still cover them. A build with a
`FocusManager` listener printing to the console showed where the focus went,
which screenshots couldn't, since Material's focus highlight on the map's icon
buttons is faint.

Measure's keyboard hints were twice the length of the mouse's: *Press Space
to measure from the crosshair* needed 315 px where a 320 dp phone leaves 216,
so the card wrapped and changed height with each reading. They are now as
short as the mouse's (*Press Space to measure*, *Move, then press Space*,
*Press Space at three points*), and a test with the bundled Roboto checks
every reading fits on one line at 320 dp. The crosshair they no longer name is
right there on the map.

Still open: areas print without grouping (`369900.3 ha`). And the items left from the
review: choosing a shape on the map by Tab, the hover card, the narrow sheet's
grabber and the OpenStreetMap credit link.

## 2026-12-15 — Drawing from a keyboard

The biggest gap the keyboard review found was that a corner could be placed
only with a pointer. Now a crosshair stands in the middle of the map, or of the
part a sheet leaves showing: the arrows move the map under it, Space adds a
corner there, [ and ] choose the corner before or after and bring it under the
crosshair, and M moves the chosen one to it. Measure takes Space the same way.
Dashes show the edges a corner would make, and a ring shows where it would
snap.

The handles were going to become focusable, with the arrows nudging the chosen
one. Rejected: a property with forty corners would put forty Tab stops between
the map and *Save*. Choosing with [ and ] keeps the map a single Tab stop, and M
moves a corner without needing a way to move each one separately.

flutter_map's own arrow panning glides while a key is held. That's good for
travelling but can't place a corner to a metre, and its focus node sat where the
page couldn't draw a ring around it. The map now gives flutter_map a node of
its own, `_mapKeys`, with panning off, and steps the camera itself: 64 px, or 4
with Shift, through `CameraGlide` from where it is heading, as zoom does. Space
aims from the heading too, or a quick Space lands short of a step still gliding.
`_drawKeys` above the page no longer takes the focus; it only hears Esc and
Ctrl+Z from wherever the focus is.

`KeyboardInUse` decides when the crosshair and ring show. Flutter's own
`highlightMode` counts a mouse as a keyboard, so it listens to the hardware
keyboard and the pointer router itself: a key turns it on, a press turns it off.

Two surprises came from giving the map the focus. A `Focus` adds a semantics
node, and once the map's node was focused, every corner's label merged into it.
A screen reader would have heard the map as one blob, and
`find.bySemanticsLabel('Corner 1')` found the whole map, so every test that
measured a corner by it measured the map's middle and passed anyway. Corner
handles and *You are here* are containers now, and `_drawKeys` adds no
semantics.

Still open from the review: Tab reaching a shape on the map to choose it, the
hover card for the keyboard, the narrow sheet's grabber and the OpenStreetMap
credit link. Drawing has only been driven in tests, not by hand in the app.

## 2026-12-15 — The map from a keyboard

The user asked how keyboard-accessible the map is. Read from the code, not
driven: about 5 out of 10. Getting about is fine — every control is a labelled
button, the panel lists properties and paddocks as focusable tiles, the arrow
keys pan (flutter_map's default), and drawing has Esc, Ctrl+Z, Enter and Delete.
Making things is not: a corner is placed only by a tap on the map, so drawing,
redrawing and Measure need a pointer, and Import is the only way to a boundary
from a keyboard.

Fixed this session, the one outright bug: the farm's own results in *Find a
paddock or place* showed only while the field had the focus, so Tab into them
put them away. They now show while anything in the finder has it, and the
finder is its own `FocusTraversalGroup`. Without that, Tab went from the
clear button to the map controls on the same row, since the default order is
reading order across the whole screen. The arrow keys now light a result for
Enter, with the focus kept in the field, a combobox's way. Submitting
unfocuses a `TextField` by default, which emptied the farm's list after every
place search; the finder takes the focus back, but only when Enter is held on
a hardware keyboard, so a phone's keyboard still goes away from the results.

Still open, roughly in order of worth:

- A keyboard way to draw: a crosshair at the map's centre, panned by the
  arrows, a key to drop a corner there; corner handles focusable, the arrows
  nudging the chosen one. Handles are `Listener`s today
  (`boundary_editor.dart`).
- The map's focus shows nothing, so nobody can tell when the arrows will pan,
  and there is no key to zoom (`enableRFZooming` is off; + and − are unbound).
- Drawing takes the focus to `_drawKeys`, above flutter_map's own node, so the
  arrows stop panning while drawing.
- Pointer-only, lesser: property labels and shapes on the map, the hover card,
  the narrow sheet's grabber, and the OpenStreetMap credit link.

## 2026-12-15 — The map on Home

The user asked for a way from Home to the map, now the map is mostly done.
Rather than one more figure tile, it is a section with a small still map
of everything drawn, since Home already has a section for each page and
the shapes are the one thing no figure says.

It is held still (`InteractiveFlag.none`, no keyboard), so a drag over it
scrolls Home and a tap anywhere opens the map. The tap is an `InkWell`
laid among the map's own layers, under the imagery credit, so the credit
stays a link. Paddocks are filled stocked or empty whatever the map is
coloured by: any other colouring needs its legend, which a preview has no
room for. It takes the base and place names chosen on the map, and its
tiles come through the same `MapServices`, so Home now reaches for tiles
as the app opens. The camera is placed only as a map is made, so the
preview is keyed by the extent and made again when what is drawn changes.

To draw the shapes the same way, `_Palette` left `map_page.dart` for
`map_palette.dart` as `MapPalette`, unchanged.

Home's new "Map" heading matched a map test that went back to the map by
the text "Map"; it now taps the rail's.

While this was done another session was working on keyboard use of the
place search, uncommitted in the same tree. Its two new tests fail in
that unfinished state; this change leaves both its files alone.

## 2026-12-15 — The hover card is pinned to the shape

The user wanted the card that shows what a click would choose tied to the
shape rather than the pointer, and to look like a pin pointing at it.

It now points at the shape's own label: a paddock's at the polylabel point
flutter_map draws it at (the same calculator, so the same point), just
above the label's text, measured as the label layer measures it; a
property's at the pill above its north edge. The card goes above, or
below where there's no room, as for a property near the top of the map,
and a square turned on its corner, half under the card, is the point.
It is laid out with a `CustomMultiChildLayout` because the point's place
depends on the card's size, which a single shape around both couldn't
know before layout.

It moved from the stack over the map into the map's own layers, so it
rebuilds with the camera and goes with the shape as the map is panned or
zoomed. That puts it under the map's controls and the search rather than
over them, which seems right for something that belongs to the map.

When the label is out of sight, zoomed in or panned, pointing at it would
put the card at the edge pointing off the map. Instead the ring, on the
screen, is clipped to the view (Sutherland–Hodgman, since the view is a
rectangle) and polylabel finds the middle of what is seen. That point
moves as the map does, which is the honest answer for a shape larger
than the view.

The tests measure the pin against the label rather than against the
pointer: still when the pointer moves within the shape, moved with a pan,
below a property's name, and inside the map with a label panned away. A
throwaway golden rendered both cases to look at, and was deleted.

## 2026-12-15 — No overlaps from redrawing a property or importing

The user asked for the overlap check to reach the two places left out of
the last change: redrawing a property, and importing.

A redrawn property now has the other properties as its draft's
`neighbours`, so an overlap is red while drawing, and Save offers the trim
first. Its paddocks are then checked against the trimmed boundary rather
than the drawn one, since a trim can leave one out that the drawing took
in.

That raised a hole in the existing widening: a property widened to take
in a paddock, drawn or imported, could be pushed over its neighbour.
Rather than chase it in a loop of trims and widenings, a widening that
would overlap another property is refused, with the reason in the
dialog. The user then redraws, which is where the conflict has to be
settled anyway.

Importing checks paddocks against the property's drawn paddocks that
stay (not those a shape in the file replaces) and against the file's own
shapes before them. File order decides which of two overlapping shapes
gives way: the later one. A shape going to the property's boundary is
trimmed off the other properties, then the paddocks are checked against
it. Each kind of overlap gets one dialog, *Trim to fit* or *Go back*, and
if any shape would be left in pieces it can't be trimmed.

One slip on the way: with a property chosen for a new paddock, the
drawing panel took the new rule for a redrawn property and looked up
other properties' names for a paddock's neighbours, which threw. The
existing test *names nothing until it fits* caught it.

## 2026-12-15 — A new property is trimmed off the properties it overlaps

This settles the question left open when new properties arrived: the user
asked for a new property that overlaps its neighbours to be offered a
trim, as a paddock is. The other properties are now the draft's
`neighbours` rather than `nearby`, so an overlap shows red while drawing
and the panel names it, and Save offers *Trim to fit* before the name is
asked for. *Keep drawing* goes back with nothing saved.

The paddock's trim moved into `_trimOff`, shared by both, which takes the
neighbours as (name, shape) pairs and says which kind don't overlap.
Redrawing a property still isn't checked against its neighbours, and
nor is importing; both are left until asked for.

## 2026-12-15 — A new paddock's property was missing while it was drawn

The user found that drawing a new paddock didn't show the property it goes
in, the one outline they needed to draw up to. While drawing, the map
leaves out the chosen shape, so a boundary being redrawn doesn't sit over
its old self; but for a new paddock the chosen shape is the property. Its
corners still snapped to it, unseen. Redrawing a paddock had the milder
form: its property showed, but only as a faint grey guide like everything
else.

In both, the property a paddock must lie within is now drawn as a guide
that stands out: 3 px, dashed as properties are, in the hover colour,
white over imagery and black over streets, so it is still not amber and
the shape being drawn stays the only one in colour. Redrawing a property
still leaves its old outline out. The tests read each property's outline
width while drawing, and three of them fail without the change.

## 2026-12-15 — A property can be drawn new on the map

The map could draw a new paddock but not a new property, and with no
property at all it showed no way to add anything: a farm's first property
had to be made on the Properties page and then drawn from the map's panel.

The user suggested one contextual button: a new property with nothing
chosen, a new paddock with something chosen. It was turned down because a
first tap on the map now chooses the property, so the button would almost
always mean a paddock, and reaching a property would need the choice
cleared first, which nothing on the screen says. On a phone, with no
hover, the tooltip couldn't even say which it meant. Instead there is one
*Add* button with a menu: *New property*, *New paddock*, and *Import from
file…* folded in from its own button. What is chosen shapes the labels
and the order, not the meaning: *New paddock in Riverbend Downs*, first
while something is chosen. With no property yet the button skips the menu
and draws one, since nothing else could be added.

A new property is drawn as a new paddock is, and named last: Save asks for
its name and PIC, the same dialog as the Properties page, and the property
is created with its boundary in one insert (`createProperty` takes a
boundary now), so a cancelled drawing leaves nothing behind. It is a third
`MapDraw`, `newProperty`, drawn with nothing chosen, and the camera stays
where it is, since that is where the user went to draw it. It has no URL
form; nothing links to it yet.

A correction to what I told the user beforehand: I said a property being
drawn is kept clear of the properties around it. It isn't; like a redrawn
property, it only snaps to them. Whether properties may overlap is still
open.

## 2026-12-15 — A click on the farm's own search results did nothing

The user found that clicking a paddock or property in the search's results
did nothing on the web: no choice, no camera. The farm's own results show
only while the field has the focus, and Flutter drops a text field's focus
on a press outside it, on the desktop for a mouse and in a browser for any
pointer. So the press took the focus, the next frame put the results away,
and the release landed on the map beneath. Nominatim's results were spared,
since they don't depend on the focus. It had been so since the farm's own
results were added; listing them before anything is typed made it easy to
find.

The tests missed it twice over: they run as Android with a touch pointer,
the one case that keeps the focus, and `tester.tap` presses and releases in
the same frame, so even a mouse tap reached a list not yet rebuilt. The new
test clicks with a mouse and pumps a frame between down and up, and failed
until the fix.

The fix is Flutter's own for this: the results card is a
`TextFieldTapRegion`, so a press on it counts as within the field and the
focus stays until a result is chosen, which puts it away on purpose. The
trap is written into CLAUDE.md's Tests section.

---

## 2026-12-15 — A panel that puts away, and the farm listed before typing

Two requests for room and reach. On a wide window, the panel beside the map
now slides away with *Hide panel*. At the user's asking it and *Full
screen* are a box of their own at the top of the map's controls, above zoom
and the rest: both give the map the screen, where the others move within
it. It sits
among the controls rather than as a tab on the panel's edge, because an edge
tab half way down would run into the second group of controls on a short
window, and one button that both hides and shows is simpler than two in two
places. The choice is kept in the `map.panel` setting, as the base and place
names are. Put away, the panel still holds what is chosen: a tap still
chooses, the hover card still describes, and the toggle brings it back. It
isn't opened on its own when something is chosen or drawn, since the user
put it away for the room. While put away, nothing in it takes a tap, the
focus or a screen reader. The slide is a width animation of 250 ms, cut
when motion is reduced, with the panel's content laid out at its full
width throughout so it slides rather than squeezes.

The search over the map now lists every property, each with its paddocks
beneath, the moment it has the focus, before anything is typed; typing
narrows it as before, to six. Nominatim is still asked only on submit. A
very large station's list is long, but it scrolls in the same 360-pixel
card, and narrowing is a keystroke away.

---

## 2026-12-15 — A double tap goes to what it chooses

The user asked for a double click to bring the camera to the property or
paddock that a click would choose at its start, while two separate clicks
keep going a layer at a time.

The easy way, `onDoubleTap` on the shapes' GestureDetector, was rejected:
a recognizer that might see a double holds every single tap until the
double-tap timeout has passed, and choosing would lag by 300 ms. Instead
each tap still chooses as it lands, and `_tapOn` remembers it, with what it
chose, for `kDoubleTapTimeout`. A second tap within that time and within
`kDoubleTapSlop` is a double: it doesn't go a layer deeper, but keeps what
the first chose and glides the camera to it. So a double tap on North Flat
with nothing chosen goes to Riverbend Downs, and with Riverbend Downs
chosen, to North Flat: what was selectable when it began. The window is a
`Timer` rather than a clock reading, so tests drive it with `pump`.

flutter_map's own double-tap zoom stays on for the bare map. Over a shape
it never fires, because the shapes' tap recognizer wins the arena and
flutter_map's tap detector never sees the first tap; a glide interrupted by
a flutter_map zoom would have stopped short, and the tests that check where
the camera ends would have caught it. The property's name label takes a
double tap the same way.

---

## 2026-12-15 — The card and labels follow what a click chooses

The user found the hover card still described the paddock under the pointer
while the property was what was lit and what a click would choose. The card
now describes the same shape as the light, so the "Click for …" line, which
only papered over the mismatch, is gone. The card changes on the click
itself, as the light does, without the pointer moving.

They also asked that a paddock's label be quieter until it can be chosen.
`_inReach` mirrors `_tapping`: a paddock is in reach once its property is
chosen, once any paddock is chosen (a tap keeps to that depth), or where no
drawn property lies beneath it. Out of reach, its label drops to 45%
opacity and its shadow to 30%, so names stay readable over imagery but sit
back. Only the labels change; colour-by fills stay as they are, since they
carry the legend's meaning whatever is chosen.

---

## 2026-12-15 — Lighting what a click would choose

The user pointed out that hovering a shape lit nothing on the map; only the
card beside the pointer said what was there. Now the shape a click would
choose is outlined, white over imagery and black over streets, 3 px, with a
15% wash of the same, dashed for a property as its own outline is. Amber
stays only for what is chosen, as the map's colour rule has it, and where
the lit shape shares an edge with the chosen one the amber is drawn over.

What is lit is what a click chooses, not the shape under the pointer. With
the property-first order, pointing at a paddock with nothing chosen lights
the property, which is the honest preview. Pointing at what is already
chosen lights nothing more.

The lit shape lives in its own notifier, `_lit`, derived from `_hovered`, so
the layer rebuilds when what is lit changes rather than on every pointer
move. Touch has no hover, so nothing changes on a phone.

---

## 2026-12-15 — Reaching a property its paddocks cover

The user found that a property whose paddocks are drawn flush, edge to edge,
can't be chosen on the map: every tap inside it lands on a paddock, which is
drawn over it. Its label above the north edge and the paddock's details both
led to it already, but neither is where a hand goes, and the label is gone
once zoomed in past the property's edge.

The first fix took the top shape first and the one beneath on a second tap,
the usual GIS "click again to go down the stack". The user corrected the
order: the property first, then the paddock. That reads as drilling in, from
the whole to the part, which is how they think of the farm.

So `_tapping` walks flutter_map's hit list bottom up. With the chosen shape
among the hits, a tap takes the one above it, wrapping from the paddock back
to the property. Otherwise it keeps to the depth already chosen: with a
paddock chosen, a tap on another paddock takes it at once, rather than
climbing back to the property and costing a second tap for every move
between paddocks. With nothing or a property chosen, it takes the property.
A paddock drawn where no property shape lies under it is taken on the first
tap, there being nothing else.

With a mouse, the hover card still shows the paddock under the pointer, and
ends "Click for Riverbend Downs" whenever a click chooses something other
than the card's own shape. The card is refreshed on the click itself, since
the pointer hasn't moved and would otherwise leave the old hint up.

Considered and not done: a tap on a shape's edge choosing the property, or
long press for a list of what lies beneath. Both are harder to find than
tapping again, and long press is free for something else later.

Open: two taps in quick succession are flutter_map's double-tap zoom, so the
second tap has to be a deliberate one. If that proves awkward on phones, a
chip in the paddock's sheet ("In Riverbend Downs") is the fallback.

---

## 2026-12-14 — The area on the map while drawing

The user asked for the area inside the shape as it is drawn, as the edges'
lengths already were. It is a pill like theirs, a size larger, in the
chosen area unit, drawn above the fill and below the corner handles.

- **Placed by polylabel**, the point deepest inside the shape, through
  flutter_map's own `PolygonLabelPlacementCalculator.polylabel`, so no new
  dependency. A centroid falls outside an L-shaped or bent paddock.
- **Only for a closed, simple shape**: three corners or more, edges not
  crossing. A crossed shape is already red and has no meaningful area.
- **Gone while the shape is under 120 by 60 px on the screen**, as edge
  lengths go under 80 px, rather than spilling past it.
- **Measuring an area** shows it too, since it draws through the same
  `draftLayers`.

---

## 2026-12-14 — Full screen for the map

### What prompted it

The user wanted the map able to use every pixel. With its bar already gone,
what remained was the shell's rail or bottom bar, the wide layouts' header,
and outside the app, the browser's toolbar or a phone's system bars.

### Done

- **`FullScreen`** (`lib/shell/full_screen/`), a notifier the router
  creates and provides through `FullScreenScope`. The map offers it as a
  control; the shell honours it only while the map is the page shown, by
  `AdaptiveScaffold(fullScreen:)` leaving out its navigation and header.
- **The page keeps its state.** The page's slot in the rail layout's row is
  keyed, so the rail going leaves it in place; a test chooses a paddock,
  goes full screen and back, and finds it still chosen.
- **Outside the app:** on Android and iOS, `SystemChrome` immersive sticky
  mode, and the bars back on leaving. In a browser, the Fullscreen API
  through `dart:js_interop`, behind the same conditional import pattern as
  the database connection, and a `fullscreenchange` listener so the app
  follows when the browser's own Esc leaves first. Desktop windows are left
  as they are.
- **Ways out:** the control, Esc (when not drawing or measuring, whose Esc
  comes first), Back after it has cleared drawing, measuring and what is
  chosen, and the map going offstage, as *Open paddock* does.

### Decided, and why

- **No new dependency.** Desktop full screen would need `window_manager`,
  which supports only the three desktops; a plugin that misses a target is
  exactly what the dependency rule guards against. The browser needed no
  `package:web` either: three `@JS` members do it.
- **The platform check for the phone's bars is not a layout decision.**
  Only Android and iOS answer `setEnabledSystemUIMode`; the desktop
  embedders throw for want of it.
- **Safari on an iPhone has no Fullscreen API** for a page, so there the
  app's own navigation goes and the browser's stays. That's checked for,
  not assumed.
- **Not kept between visits, and not in the URL.** It is a way of looking,
  not a place.

### Open

- Desktop full screen, if anyone asks: `window_manager`, behind a
  conditional import, with the dependency rule reopened.
- The browser branch is compiled by `flutter build web` but not run by any
  test; it needs a look in Chrome and Firefox.

---

## 2026-12-13 — The map is one page

### What prompted it

The user, looking at the map's bar reading *Home › Map › Hell*: the map
should keep its room, and needs no crumb or route for each property and
paddock. Everything it does should be done on the map.

### Done

- **What is chosen, and whether it is drawn, is the page's own state**,
  not `?paddock=` / `&draw=` in the URL. The bar stays *Home › Map*.
- **Links in still work.** *Show on map* and *Draw on map* from a property
  or paddock page still go to `/map?paddock=…` (with `&draw=1`). The page
  takes that as where to start, then drops it from the URL with
  `Router.neglect`, so the URL never names something no longer chosen and
  no history entry is added.
- **Back unwinds the map first**: drawing (asking if anything is unsaved),
  then measuring, then what is chosen, before it leaves the map.

### Decided, and why

- **Links in were kept.** Pages outside the map have no other way to open
  it at a paddock, and the routes cost nothing in the map's own space.
- **A reload no longer returns to what was chosen.** That was the price of
  a plain URL, and a map opened afresh fits everything anyway.
- **Back on a phone clears before leaving**, as map apps do. Without it,
  dropping the URL state would have made back leave the map from any
  choice, where before it stepped back through them.

### Then, the bar went too

The user asked for the actions on the map and the bar hidden. It is hidden
at every width, not only on phones: with its actions gone it would hold
*Home › Map*, which the rail or bottom bar already says. *New paddock* and
*Import* are a second group under the map's controls, put away while
drawing as before. The page sits in a `SafeArea`, so nothing is under the
status bar. The wide shell's app-title header is the shell's, above every
page, and stays.

Losing the crumbs loses their `mayLeave` ask before discarding a drawing.
Back still asks. The rail and bottom bar don't, and needn't: asked for a
guard on them, a probe showed nothing is discarded. The shell is a
`StatefulShellRoute.indexedStack`, which keeps every destination's page
alive, so a drawing waits, corners and all, until the map is opened
again. A guard would have asked to discard what is kept, so there is none,
and a test now holds the drawing to surviving the trip.

### Open

- After that trip, each corner's screen-reader label is merged into the
  banner's until the drawing next changes. The corners are drawn and work;
  only their own labels are lost. Likely Flutter rebuilding semantics for
  a page coming back onstage.

---

## 2026-12-13 — Colour by: the map shows the farm

### What prompted it

Step E, the last step of the map plan that doesn't wait on a deferred
decision. The map showed only stocked or empty; a manager wants to see where
the stock is, how hard each paddock is carrying, and which have rested.

### Done

- **Colour paddocks by** stocked or empty (as before), head, head per
  hectare or acre, days since grazed, or animal, chosen under *Layers* and
  kept as `map.colourBy`. `Shading` (`colour_by.dart`) turns the choice
  and the drawn paddocks into a fill for each and the legend's entries.
- **Days since grazed is derived.** `PaddockSummary.lastGrazed` is the
  latest movement that changed an empty paddock's head, from a fold over
  the ledger in `watchOverview`. Ageing and tagging in place are left out,
  since they change no paddock's head. Nothing is stored.
- **A legend** in the map's bottom start corner, above the scale bar, and
  lifted with the sheet on a phone. A tap folds it to its title. It is
  hidden while drawing, when every shape is a grey guide.
- **Animal labels say what they are.** Coloured by animal, a paddock reads
  "40 cattle".

### Decided, and why

- **The palette was checked, not chosen by eye.** The dataviz validator ran
  each candidate against an imagery-like and a streets-like surface. The
  scales are one blue: over streets, darker for more, and over imagery,
  lighter for more, so the faint end still clears 2:1 against each. Blue
  sits furthest from amber, and from the greens and browns of pasture.
- **Three animals, not nine.** Every five-hue set failed the colour-blind
  check, and orange and yellow sit too close to the amber that marks what
  is chosen. Cattle, sheep and goats are what stations run; anything else,
  or a paddock with two, is *Mixed or other* in grey. Sheep and goats are
  close for deuteranopes over imagery, so the label naming the animal is
  the second cue the validator asks for.
- **Round steps, at most four.** Equal steps of 1, 2, 2.5 or 5 times a power
  of ten read as plain ranges ("11 to 20"), where quantiles would give odd
  ones that shift each time stock moves. Only the steps reached are listed.
- **Stocked or empty has no legend**; it is the default, and what it means
  shows on the map.
- **Fills at 60%**, so the ground still shows; the legend shows each colour
  whole.

### Open

- B2 (offline areas) waits on the keyed imagery provider, and snapping to
  roads, rivers and title boundaries waits on its data source. Both were
  deferred today.
- DSE per hectare needs a rating on each class, a migration, and waits
  until someone asks.

---

## 2026-12-13 — The map on a phone: a sheet, Layers, one search

### What prompted it

Step D of the map plan. Two decisions were deferred first: which keyed
imagery provider to move to (B2, offline areas, waits on it), and where
road, river and title-boundary lines would come from for snapping (the last
item of Step C). Neither blocks the phone work.

### Done

- **A sheet over the map on a narrow window.** The details, or the drawing
  panel, are a `DraggableScrollableSheet` over the full-height map instead
  of a fixed panel below it. It starts tall enough to act on, drags down to
  its heading or up to the map's whole height, and a tap on its top steps
  it up. The scale bar and the tile servers' credit are lifted by the
  sheet's height as it moves, and fitting the camera leaves room for it, so
  a chosen paddock isn't framed behind the sheet.
- **Layers.** One button opens a menu holding Satellite and Streets and a
  new *Place names* switch for the Esri reference overlay. The credit names
  the overlay's sources only while it is drawn.
- **One search.** The box over the map, now *Find a paddock or place*,
  lists the farm's own properties and paddocks as they are typed, by name,
  property or PIC, above any place results. Nominatim is still asked only
  on submit.

### Decided, and why

- **The peek is the details' own heading**, not a copy of the hover card:
  name, property, head and area are already its first lines, so the sheet
  only had to be tall enough to show them (116 px). A separate peek layout
  would have been a second thing to keep in step.
- **The sheet's size is read from its controller**, not from
  `DraggableScrollableNotification`, which fires only when the size
  changes and not when the sheet first appears. Until it is laid out, the
  size it starts at stands in.
- **Two controllers, one for details and one for drawing**, keyed apart, so
  starting to draw opens the sheet at the drawing panel's height rather
  than wherever the details sheet was left.
- **The details' list drags the sheet on every platform.** A
  `PrimaryScrollController` only passes itself down on touch platforms by
  default; layout keys off width, so a narrow desktop window gets the same.
- **Own places match every word, in any order**, the rule `SearchPicker`
  uses, so "flat north" finds North Flat.

### Open

- Step E: colour by, with a legend.

---

## 2026-12-13 — Drawing as farms are fenced: neighbours, new paddocks, measure

### What prompted it

The next step on the map: drawing the way farms are actually fenced.
Paddocks sit side by side and share fences, so a fence drawn twice should
land in the same place, and two paddocks shouldn't claim the same ground. A
paddock should be creatable on the map, not only drawn for once it exists,
and distances and areas should be measurable without saving anything.

### Done

- **Corners snap to neighbouring paddocks.** A paddock's draft takes the
  property's other drawn paddocks as guides, after the property's own
  boundary. A property's draft snaps to neighbouring properties.
- **Overlap is shown and trimmed.** Any part of a paddock over a neighbour
  shows in red with the panel naming it, and Save offers *Trim to fit*,
  which cuts it back to the neighbour's edge. `partsInside` and `trimmedBy`
  join `boundary_fit.dart`, on the same 5 cm plane as the rest, so a fence
  snapped to a neighbour's edge isn't counted as overlap.
- **New paddock** in the map's bar replaces *Draw*, which asked which
  property or paddock to draw from a list of everything. Existing ones are
  still redrawn from their details or their pages.
- **Measure**, a map control: a distance along the points tapped, or the
  area and perimeter they enclose.

### Decided

- **Overlap blocks saving, with the trim offered**, the same as the rule
  that a paddock lies within its property. The open question was whether
  to only warn. Fences don't cross, and an overlap double-counts ground. A
  *Save anyway* in the same dialog would turn it into a warning if that is
  ever wanted.
- **Trim, then widen.** A paddock over both a neighbour and its property's
  edge is trimmed first, and the trimmed shape is then checked against the
  property.
- **A trim that leaves pieces or a hole is refused**, as a widening that
  leaves the property in two is. One paddock wholly inside another is a
  mistake to redraw, not something to cut around.
- **The property comes first for a new paddock**, so the URL can say where
  it is drawn (`&draw=new` on a chosen property). That way overlap and the
  property's edge show live, as they do when redrawing, rather than only
  on Save. The name is asked last, so a shape given up on leaves nothing
  behind.
- **`setBoundaries` returns the new paddocks' ids**, so the map can choose
  the paddock it has just created.
- **Measure has Distance and Area modes** rather than closing on a tap of
  the first point, which the tap that selects a corner would also do. It is
  a `BoundaryDraft` that is never saved, which reuses the handles, the
  snapping, undo and the edge lengths. It isn't in the URL: nothing is
  kept, and nothing is lost by leaving.
- **A tap on a shape while measuring is a point**, not a choice, so the
  shapes stop taking taps then, as they do while drawing.
- **Snapping to title boundaries, roads and rivers waits** on where those
  lines come from: state cadastre, OpenStreetMap, or both.

### Found

- The measure card's first layout put Distance, Area and Done in one row,
  which overflowed in the tests' wide font and would have overflowed on a
  phone. Done moved down beside Undo and Clear.
- Markers sit on whole pixels, so a snapped corner is up to half a pixel
  from where the map projects it. The snapping test now allows 0.1 px. The
  tap it checks was 9 px off.
- Four drawing tests had drawn House Yards across the middle of the
  property, over North Flat and Creek. The overlap rule caught them, as it
  should, and they now draw in its empty quarter.

### Open

- Importing doesn't check overlap between paddocks. It would need a choice
  for each overlapping shape, as the widening already asks.
- Nothing checks properties for overlapping each other.
- Not yet tried by hand: trimming a real paddock, New paddock on a phone,
  and measuring along a fence.

---

## 2026-12-13 — Imagery already seen, offline

### What prompted it

Next on the way to a better map: working where there's no signal, which on
a station is most of it. Downloading a property ahead of time waits on
choosing an imagery provider whose terms allow it, so this session did the
half that needed no decision: making imagery already seen dependable
without a connection.

### Found

- flutter_map 8.4 keeps every tile it is shown on native platforms, up to
  1 GB, but a kept tile past the freshness its server gave it is fetched
  again, and when that fails it is drawn **blank**, not stale. Offline,
  anything seen more than a few days ago was gone.
- Moving the cache into application support, as first planned, would have
  done harm. That directory is backed up: to iCloud on iOS, and on Android
  by Auto Backup, which skips an app's whole backup past 25 MB, the
  database with it.

### Decided

- **Answer a failed fetch as 304 Not Modified.** `TileClient` wraps the
  tile layer's HTTP client. When the server can't be reached it answers
  "not modified", and flutter_map's own loader draws the kept copy. That is
  HTTP's `stale-if-error`. Its 304 carries the request's validators back,
  so the next request online is still conditional. A tile never kept still
  fails, and the map's background shows behind the shapes as before.
- **Rejected: a long `overrideFreshAge`.** It would get the same offline by
  never refreshing online for 90 days.
- **The cache stays in the OS cache directory.** Clearing viewed tiles when
  space runs low is what that directory is for. Downloading an area ahead
  of time, which the user asks for, is different: it needs a directory the
  OS won't clear, kept out of backups, and comes with that work.
- **A notice says when the map can't reach its imagery**, under Find a
  place, and what that leaves showing. In a browser, where nothing is kept
  but the browser's own cache, it says the imagery can't load. When the
  server answers again, the notice goes and the tile layers fetch again
  whatever was left blank.
- **A cancelled tile isn't a failure.** flutter_map cancels tiles scrolled
  past, which `http` reports as `RequestAbortedException`, a
  `ClientException`. It is passed through rather than marking the map
  offline.

### Tested

`test/tile_client_test.dart` runs flutter_map's own tile loader, without a
connection, against a kept tile a day stale. With `TileClient` it draws the
tile. Swapped for a plain client, the same test fails, which was checked.
That pins the one behaviour of flutter_map this depends on, so an upgrade
that changes it fails there.

A first version of that test hung: its completer was made in the test's
fake-async zone and completed from the real one, so the result was queued
where nothing ran it.

### Open

- Not yet tried on a device with the network off.
- Every tile still tries the network first. With no network at all that
  fails at once. On a weak signal it could wait for a timeout per tile. If
  that shows up in use, skip the network for a short while after a failure.
- Downloading an area ahead of time still waits on the imagery provider.

---

## 2026-12-13 — The map's polish: glide, scale, lengths, keys, labels

### What prompted it

The user wants the map to be state of the art. Reviewed against onX, Gaia
GPS, Felt and farm mapping tools, it rated 6 out of 10. The way to 9 was
set out in five steps: polish, working offline, drawing as farms are
fenced, phones, and colouring paddocks by their stock. This session did the
first, the polish.

### Done

- **The camera glides.** `CameraGlide` moves the camera along van Wijk and
  Nuij's smooth zoom, as d3's `interpolateZoom` does: a long way is crossed
  zoomed out, so Perth to Roma reads as a flight rather than a smear. Every
  move the app makes goes through it: choosing, fitting everything, a place
  found, My location, an import, the zoom buttons. A tap on the map still
  leaves the camera alone.
- **A scale bar**, flutter_map's own, light over imagery and dark over
  streets.
- **Edge lengths and perimeter while drawing.** Each edge shows its length
  once it is 80 pixels long on screen, and the panel shows the perimeter.
  Both are measured on the same sphere as the area, through
  `Boundary.metresBetween` and `perimeterOf`.
- **Keys while drawing**: Esc, Enter, Delete or Backspace, and Ctrl/⌘+Z.
- **Labels by what fits**, the height as well as the width, the head line
  going before the name.
- **Place names over satellite**, Esri's keyless Boundaries and Places
  layer, credited with the imagery.

### Decided

- **The glide is hand-rolled**, about a hundred lines, rather than taken
  from `flutter_map_animations`. One effect didn't justify a dependency that
  would have to be checked against all six targets.
- **Flights are kept brisk**: timed by their length as d3 times them, but
  held between 250 and 800 ms. d3's own timing runs to several seconds for
  a long flight, too slow for checking a paddock. Zoom buttons take a fixed
  250 ms, and a press starts from where the camera is heading, so quick
  presses add up.
- **Reduced motion is honoured.** When the platform asks for it, through
  `MediaQuery.disableAnimationsOf`, the camera cuts.
- **Any event the app didn't make stops a glide**, so a drag or pinch
  partway through takes over at once.
- **Enter and Delete give way to a focused button.** The drawing keys hang
  off a focus node around the whole page. Esc and undo work wherever focus
  is. Enter and Delete act only while that node holds focus itself, so a
  keyboard user who tabs to Cancel and presses Enter cancels rather than
  saves. A press on the map takes focus back. The node is always in the
  tree, not added for drawing, so starting to draw doesn't rebuild the
  page beneath it.
- **Shortcut names follow `defaultTargetPlatform`**, ⌘ on Apple and Ctrl
  elsewhere. That is text, not layout, so the first invariant doesn't apply.
  In a browser it reports the host, which is the keyboard in use.
- **No roads over satellite.** Esri's roads layer draws major roads in
  amber, which on this map means chosen.

### Found

- **Offline was overstated in the review.** flutter_map 8.4 already caches
  tiles as they are viewed, up to 1 GB, on every target but the web. Two
  things undo it: the cache sits where the OS may clear it, and a tile past
  its HTTP freshness comes back blank, not stale, when the fetch fails.
  The offline work starts there.
- **flutter_map already hid a label wider than its shape**, so labels were
  less cluttered than the review said. It didn't check height, and it
  dropped the whole label.
- **Three tests checked the camera too soon** for a glide: My location and
  a place found, after 400 ms. They now wait a second, as tests already do
  after navigating.

### Open

- Nothing in this session has been tried by hand: the feel of the glide,
  whether the scale bar and edge lengths read over bright imagery, and the
  keys in a browser, where the page has to hold focus.
- The next step is offline: keeping viewed tiles usable, which needs no
  decision, and downloading a property ahead of time, which waits on
  choosing a keyed imagery provider.

---

## 2026-12-13 — Dev and main, and drawing set apart

### What prompted it

The user split the branches: `main` is what is deployed, and work is now
committed and pushed to `dev`. Then, back on the map, they wanted a clearer
line between drawing and viewing. Drawing had differed only by a crumb, the
side panel's tools and fainter outlines, so the map looked much the same
either way.

### Decided

- **`dev` took the seven unpushed map commits**, and local `main` went back
  to `origin/main`. None of the map had been deployed, so it reaches `main`
  only when `dev` is merged.
- **CI runs on `dev` too, but only analyses and tests it.** The six platform
  builds, macOS at ten times the cost, run on `main` and on pull requests, so
  the pull request that takes `dev` to `main` builds everything before it
  deploys.
- **Drawing is marked by a banner and a frame**, the user's choice over a
  View / Draw switch in the bar or a separate drawing screen. The banner
  names what is drawn. The frame is the same tertiary colour as the draft.
- **Cancel and Save moved into the banner.** That puts Save beside whatever
  blocks it, as a form's buttons sit under its blocker. It stays in reach at
  the top of a phone's map, and there is only one Save. The panel keeps the
  area, the warning about anything outside, and Undo, Delete corner and
  Clear.
- **Every other shape is a thin grey guide** with no label, and Find a place
  is put away while drawing, both the user's choices. The map controls stay:
  zooming, switching base and finding yourself are still drawing tools.
- **The map widget is kept through the change.** The banner is added above it
  in a column, and the map is keyed, so the camera stays put entering and
  leaving drawing. A test checks the camera.

### Verification

- `flutter analyze` clean and the full suite passing. A new test enters
  drawing from *Redraw boundary* and checks the banner, Find a place gone,
  the guides thin and unlabelled, the camera unmoved, and Cancel in the
  banner leaving.
- Rendered with real fonts: viewing and drawing on a wide window over
  satellite, and drawing on a phone over streets.

- **What is chosen became amber**, at the user's asking, since the tertiary
  colour that outlined it now means drawing. Amber is the one colour nothing
  else on the map uses: the draft and frame are tertiary, a fault is the
  error colour and My location is blue. It is bright over imagery and a
  deeper gold over streets, where pale amber is lost among the roads. The
  chosen property's label turns amber too.
- **The chosen outline is drawn twice.** A property's paddocks are drawn
  above it, sharing its edges, so its amber dashes were mostly hidden. A
  second outline over everything takes no taps, so a tap inside still
  chooses the paddock beneath, and a test checks that.

---

## 2026-12-05 — Paddocks within their property

### What prompted it

Trying the map by hand, the user drew a paddock straight across its
property's boundary, and the app saved it. They asked for that to be
refused with a warning, offering to widen the property or go back and redraw,
and for corners to snap to the property's boundary to make that easy. They
also found that choosing something undrawn sent the camera off to the whole
country.

### Decided

- **A drawn paddock lies within its drawn property, everywhere a boundary is
  saved**: drawing a paddock, redrawing its property short of it, and
  importing. A rule only drawing kept would be broken by the other two.
  Where neither is drawn there is nothing to check.
- **The warning comes at Save, as asked, but the cause shows as it is
  drawn**: the part past the boundary is red on the map and the panel says
  so. Save stays enabled, since the dialog is how the property gets widened.
  Anything else that stops a save is still a blocker.
- **Widening is a polygon union.** The paddock and the property are united,
  and any gap they enclose between them is filled, since one ring has no
  holes. A paddock that doesn't meet the property can't be taken in: the
  result would be two parts. The dialog says so and offers only to go back.
  Paddock and property are written in one transaction.
- **Redrawing a property short of its paddocks asks the same**, widening what
  was drawn instead.
- **Snapping**: a corner within 18 px of a guide's corner goes onto it, else
  within 14 px of an edge onto the edge. Measuring on screen keeps the reach
  the same at any zoom, and zooming in is how to put a corner just inside.
  The snapped point is placed along the edge in degrees, the straight line
  the boundary is, so it lies on it exactly. Paddocks snap to their
  property, and a property to its paddocks. Snapping to neighbouring
  paddocks wasn't asked for.
- **`polybool` for the union and difference**, rather than writing them.
  Clipping two polygons that share edges and corners is exactly the
  degenerate case hand-written clippers get wrong, and snapping makes it the
  usual case. It handled a shared edge, a corner 4 mm off, a hole and a
  disjoint shape in a scratch run before it was added. Its tolerance is a
  fixed 1e-10 in its input's units, so `boundary_fit.dart` gives it a plane
  in metres scaled to make that 5 cm. That is more than two seven-place
  roundings can move a corner, and less than anyone draws by hand.
- **`importBoundaries` became `setBoundaries`**, since saving a paddock and
  its widened property writes through it too.
- **Choosing something undrawn leaves the camera alone.** The focus fell back
  to everything drawn, or Australia, so with properties far apart the map
  jumped across the country. An undrawn paddock still goes to its property's
  boundary, where it will be drawn.

### Dead ends and bugs

- The first render of the dialog came out empty. A dialog is its own route,
  above the page's repaint boundary, so the capture has to start from the
  dialog.
- Signing timed out again when the camera fix was committed, the passphrase
  having expired from the agent.

### Verification

- `flutter analyze` clean and 452 tests passing. New ones:
  - the geometry: shared edges, a corner a centimetre out, the part that
    pokes out and its area, widening, a filled gap, a shape that doesn't
    meet;
  - the sample farm's paddocks lying within their properties;
  - on the map: snapping to a corner and an edge, and the saved corners
    exactly on the boundary; a paddock past its property, kept drawing then
    widened; one apart from it, which can't be; a property drawn short of
    North Flat, which takes it in;
  - importing a paddock past the property, gone back from, then widened;
  - the camera staying put for an undrawn property, and going to the
    property for an undrawn paddock. It fails without the fix, landing in
    the middle of Australia.
- The snapping test fails with the reach set to nothing.
- The red part and both dialogs rendered with real fonts, wide and on a
  phone.
- `flutter build web` passes.

### Open

- Paddocks saved before this may lie outside their property, as the
  user's test paddock does. Nothing flags them until one is redrawn.
- Paddocks may still overlap each other. Nobody has asked for that to be
  refused, and snapping to neighbours would be the way to make it easy.
- No way to turn snapping off but zooming in.

---

## 2026-12-05 — The map

### What prompted it

Phase 3 of the plan. The specification asks for it in two lines: "custom map
drawing to make paddocks (admin thing)" and something "selectable/hoverable to
see properties/paddocks/numbers in them". `paddocks.boundary` had sat unused
since the schema began, waiting for it.

### Decided

- **Satellite and streets, both keyless**, the user's choice: Esri World
  Imagery and OpenStreetMap, switched on the map and kept as a setting. Esri's
  terms want an account for production use, so a keyed plan has to replace it
  before there are real users. CLAUDE.md says so where the sources are
  defined.
- **Map in the phone's bar, Tags behind More**, the user's choice. A tag is
  looked up rather than browsed, and a mob's tags are on its paddock's page.
- **Properties are drawn too**, the user's choice: schema v6 adds
  `properties.boundary`. It discards nothing. A property has no area column;
  its area is its boundary's.
- **A boundary is one outer ring**, stored as a GeoJSON Polygon in WGS 84,
  closed and counter-clockwise, seven decimal places. No holes and no parts:
  a paddock with a dam in it is still the whole paddock. Areas are measured
  on a sphere by spherical excess, within a fraction of a percent of the
  ellipsoid at a paddock's size.
- **Saving a paddock's boundary sets its area.** Rubbing one out leaves the
  area as it was. These are the first in-place updates of property and paddock
  rows; they are not ledger rows, and sync can settle them last-writer-wins.
- **What is chosen lives in the URL**, as `?paddock=`, `?property=` and
  `&draw=1`, like Activity's and Settings'. A tap on the map chooses without
  moving the camera; arriving by a link, a crumb or *Show on map* fits the
  camera to it.
- **One panel, two places.** Beside the map at two panes or more, docked
  under it on a narrow window: never over it, where it would hide the credit
  the tile terms ask for. With nothing chosen on a wide window it lists
  everything, which is how an undrawn paddock is reached.
- **Drawing**: a tap adds a corner after the chosen one; corners drag, and a
  dot mid-edge drags out a new corner. Saving needs three corners and no
  crossing edges, said as a blocker as forms do. Leaving with unsaved corners
  asks first, by Cancel, the system's back or a crumb. That last needed
  `TrailBar.mayLeave`, which any page with unsaved work can use.
- **Handles claim the pointer** with an `EagerGestureRecognizer` and follow it
  with a `Listener`, so the map's own drag recognisers can't take a drag meant
  for a handle and pan instead. A test drags a corner and checks the others
  stay put.
- **Find a place through Nominatim**, keeping its policy: on submit only, one
  request a second, results kept, the credit shown, the app named in the
  User-Agent and no contact details. Australia only, nearest the view first.
- **My location through geolocator**, asked on the first press and never at
  launch, only while the app is open, and nothing stored.
- **Import from GeoJSON, KML or KMZ**, told apart by content because a
  phone's picker can't filter by those extensions. Each shape goes where its
  name says, if it matches a paddock or the property, and otherwise to a new
  paddock, which the user can unchoose. Defaulting the rest to *left out*
  would make a fresh farm's import a row-by-row chore.
- **`MapServices` carries everything the map reaches outside the app for**:
  tiles, search, location and the file chooser. Tests pass fakes, so none
  touches the network or a channel.

### Dead ends and bugs

- **A release APK would have drawn no tiles.** Only the debug and profile
  Android manifests had `INTERNET`; the plan hadn't caught it.
- **Pub quietly dropped Linux location.** Asked for geolocator, it took
  14.0.1 to keep `dbus` at 0.8, and 14.0.1 has no Linux package. 14.1.2 has
  one, through GeoClue, which wants `dbus` 0.7. The constraint is now
  `^14.1.2`, and CLAUDE.md says to check for `geolocator_linux` in the lock.
- **The rail overflowed a short window.** With Map added and Developer in a
  debug build, the labelled rail's eight destinations ran off an 800 × 600
  window. A phone on its side was already past the limit. The rail scrolls
  now.
- **Light shapes on a light background.** Shapes over satellite are drawn
  light, and before the imagery arrives, or without a connection, they sat on
  the light placeholder. The background is dark under satellite now.
- **Save scrolled out of a phone's card** while drawing. Only the content
  above the buttons scrolls now.
- **A stream's errors don't reach a `try` around `yield*`**; they go straight
  to the output. The location errors are mapped on the stream instead.

### Verification

- `flutter analyze` clean, and 440 tests passing. The map's tests run through
  the real routes with fake services at 360, 800 and 1300 dp: tapping and
  hovering shapes, deep links, drawing by taps and drags, the blockers, undo,
  discarding, the place search, my location and importing. The importer reads
  GeoJSON, KML and KMZ fixtures, and the migration test carries a v5 farm to
  v6.
- `flutter build web`, `flutter build linux` and `flutter build apk`, all
  release, pass. macOS, iOS and Windows are left to CI.
- The map was rendered in tests with the real fonts, wide and on a phone,
  browsing and drawing, which is how the light-on-light shapes, the hidden
  Save and a corner under the controls were found. Nothing has been checked by
  hand in a running app yet.

### Open

- **A keyed imagery plan** before real users, or another satellite source.
- **Not yet seen on a device.** Tiles, search, location and import are tested
  with fakes and built, but nobody has watched them run on each target:
  location on macOS, iOS, Android and Windows least of all, since each asks
  in its own way.
- **Drawing is for anyone** until Phase 4 brings roles, when it becomes an
  admin's.
- **Leaving by the rail while drawing doesn't ask.** The draft survives a
  switch to another destination, since the branch is kept, but tapping Map
  itself returns to the map's top and drops it.
- Snapping a corner to a neighbour's, exporting boundaries, walking one with
  GPS, and keeping areas for offline use stay for later.

---

## 2026-11-16 — Export

### What prompted it

Export was the last open item of Phase 2. The specification gives it one
line: export the data in "probably just offer them all" formats. The settings
sweep had filed it as an action for a Data section of Settings.

### Decided

- **Four formats, all in this round**, the user's choice: an Excel workbook,
  CSV, a PDF report and a JSON backup.
- **Five lists, chosen each time.** Movements, stock on hand, tags,
  properties and paddocks, and templates and classes. All are ticked to begin
  with. The user chose this over always exporting everything, or only
  movements and stock.
- **Narrowed by property and dates**, the user's choice over exporting the
  whole farm always. The dates narrow movements only; the other lists are as
  they stand. Templates are farm-wide, so a property leaves them whole. A
  property's tags are those whose latest movement was there, so a tag that
  left with a sale or death appears only in a whole-farm export. The sale is
  still in that property's movements.
- **JSON is a backup, always the whole farm.** Every table as stored, deleted
  rows and settings included, with the schema version and a format version.
  A narrowed backup would not be one. Choosing JSON hides the lists and the
  range, and says why.
- **No restore yet**, the user's choice. The JSON carries what a restore
  would need, so one can be added later without changing the file.
- **`file_picker` saves the file.** A save dialog on desktop and phones,
  which writes the file itself, and a download in a browser, from one call
  on all six targets. `share_plus` cannot share files on Linux. macOS needs
  the `files.user-selected.read-write` entitlement, now in both files.
- **The workbook is written by hand.** The `excel` package was last
  published in 2024 and needs an `xml` older than `pdf` accepts. A workbook
  is six small XML parts in a zip, and `archive` was already arriving with
  `pdf`. Dates are real dates and numbers real numbers, under a bold header
  that stays in view.
- **CSV opens cleanly in Excel.** It starts with a byte-order mark so Excel
  reads it as UTF-8. Text starting with `=`, `+`, `-` or `@` gets a leading
  apostrophe, so a note cannot run as a formula. More than one list is a zip
  of one CSV each.
- **The PDF uses the bundled Roboto.** The PDF standard fonts cover Latin-1
  alone. Columns are sized to their contents. With equal widths, dates and
  tag numbers wrapped.
- **Tag numbers are written as the app shows them**, an RFID as `999
  000000000002`, which also keeps a spreadsheet from reading one as a
  number.
- **Export is in three places**, after the user, trying it in Chrome, found
  it buried at the foot of Settings. It is in the bar on Home and Activity,
  and the Data card moved to the top of Settings. The user chose those
  three over a Data destination of its own. The bar gained actions for it:
  labelled on a wide window, an icon with a tooltip on a phone, where the
  bar has room for little else. From a paddock's history, the dialog starts
  with that paddock's property.
- **Then Export became a tab of Settings**, the user's design, after
  seeing it in place. Settings has two tabs, built as the Developer page's
  are: *Settings* and *Data*. The export dialog became a panel filling the
  Data tab, and the bar's Export on Home and Activity goes there rather than
  opening anything. On a wide window the four formats are cards in a row,
  and the lists sit beside the property and dates. The panel shows the file
  name it will save, and stays after an export, ready for another.
  - **The tab is kept in the URL**, `/settings?tab=data`. Without that, a
    second Export from Home, after switching back to the settings tab,
    would go to the same location and change nothing.
  - **The tab is called Data**, not Export, so restore and the other Data
    actions have somewhere to go.
  - **The Developer page's keep-alive moved to the shell as `KeptTab`**, for
    both pages. Flutter already has a `KeepAlive`.
- **A paddock too, and choices that keep up.** The user seeded the sample
  farm with the Data tab already open, and could not then choose a property:
  the tab read the properties once, and stays alive while other pages are
  used. It now watches properties and paddocks. A paddock can be chosen once
  a property is, from that property's alone, and changing the property clears
  it. It narrows movements to those in or out of it, and stock, tags and
  paddocks to it. Arriving from a paddock's history chooses both.
- **Formats in the user's order**, PDF, Excel, CSV and JSON, named in title
  case. PDF, first, is also chosen to begin with, the user's call. The
  export bar leads its file name with the chosen format's icon, at the
  user's request.
- **Activity's query became a builder.** It also serves a one-shot read with
  no limit, narrowed by property, paddock and an end date, so the export lists
  movements exactly as Activity does. Tag lookups are now in slices of 500
  ids, as a whole ledger would pass SQLite's limit on bound variables.

### Verification

371 tests pass, 44 of them new: each list's rows and columns, property and
date narrowing, acres, a property with no paddocks, the backup's tables and
deleted rows, CSV quoting and the formula guard, the zip, the workbook's
parts, dates and escaping, the PDF taking non-Latin text, and the Data
tab's blockers, JSON, file names, a cancelled and a failed save, four widths
from 320 dp, the two tabs, Export in the bar on Home and Activity, wide and
on a phone, reaching the Data tab again after leaving it, and starting from
a paddock and its property, a property or paddock added while the tab is
open, paddocks following the property, the formats' order and the bar's
icon. The trail test now reads the bar's title alone, not its actions, and
the Settings tests scroll the settings list rather than the tabs' pager.

A throwaway render with the bundled Roboto and Material icons showed the
Data tab at 360, 800 and 1300 dp, and again at 360 and 1300 dp arriving
from a paddock. It was deleted afterwards.

A throwaway test wrote one export of each format from the sample farm, and
each was opened by something other than the app. LibreOffice converted every
sheet of the workbook, with its dates read as dates. `pdftotext` and
`pdfinfo` read the PDF as two landscape A4 pages, and its pages were rendered
and looked at. `json.tool` parsed the JSON. `unzip` listed the CSVs. The test
and the files were deleted afterwards. `flutter build web` and `flutter build
linux` passed.

### Open

- The user checked the Data tab in Chrome and was happy with it. Saving has
  not been confirmed on any target: in tests it goes through a saver that
  only keeps the file. Linux goes through the XDG desktop portal.
- Not opened in Excel proper, only LibreOffice.
- Restore from a JSON backup, and the other two Data actions, erase all data
  and restore default templates.
- An export builds on the UI thread. That is fine at a sample farm's size
  but not measured on a long ledger.

## 2026-11-15 — Three fixes from the settings sweep, and a paddock's history

### What prompted it

The settings sweep, earlier the same day, turned up three things that were
not settings. The user asked to clear all three. Fixing them left a fourth: a
paddock's Recent activity stopped at 25 with nowhere to see the rest, and the
user chose that next.

### Decided

- **Activity pages, 200 at a time.** It asked for the latest 200 movements
  and stopped there, so the Settings page's "Activity always keeps
  everything" was true of the ledger but not of the page. *Show older
  movements* at the foot adds another 200. It is a button rather than
  loading on scroll, so nothing loads that wasn't asked for.
- **A paddock's Deaths and Recently left page ten at a time**, with *Show
  more*, where they stopped at ten even under *Always*.
- **Both ask for one more than they show**, so the button appears only when
  there is something older, without a count query.
- **The app is set in Australian English.** With no locale set, Flutter's
  date picker took typed dates month first, unlike every date the app
  shows. `flutter_localizations` comes with the SDK and covers all six
  targets. The locale is fixed, not the device's, because the app's own
  dates are written dd/mm/yyyy by hand. Following the device would mean
  formatting those through the locale too, and nobody outside Australia uses
  the app yet.
- **A paddock's whole history is Activity, narrowed.** *View all* beside a
  paddock's Recent activity goes to `/activity?paddock=<id>`, so the filter
  is in the URL like the Tags search, and the browser's back works. A chip
  names the paddock and its property, since two properties can each have a
  North Paddock, and removing it shows everything. Activity, not a page of
  the paddock's own, keeps one ledger view with its paging. The paddock's
  own movement names it without a link, as on the paddock page.
- **Going there switches to the Activity tab**, as Home's links switch tabs.
  The Properties tab keeps its place, so the bar's Properties returns to the
  paddock.

### Verification

327 tests, up from 319. New ones page Activity past 200 and show no button
when one page holds everything, open a paddock's *View all* into Activity
narrowed to it and come back to the paddock from the bar, widen it again
from the chip, fit the chip's long names on a
320 dp phone, offer no *View all* for an empty paddock, page a paddock's Deaths from ten to thirty
with the oldest appearing only at the last, check that the real app's
`MaterialApp` uses the locale and formats a date day first, and check that
the death form's calendar asks for dd/mm/yyyy. The two death-date tests now
type `15/01/2001`, which the US order would refuse. `pumpPage` and
`pumpRouted` pass the app's locale, so tests see what the app shows.
`flutter build web` passed.

### Open

- Not tried in a running build. The calendar's look in Australian English,
  such as which day starts the week, has only been seen in tests.
- Activity can be narrowed to a paddock only by following a link. There is
  no control on Activity itself to choose one, or a property, or a tag.

## 2026-11-15 — Six more settings: tags, movement defaults, area unit

### What prompted it

The user asked for a sweep of the app for anything else that belongs in
Settings, to approve one at a time. The sweep put eleven candidates in three
groups. *Worth building now*: turning tags off, the default tag type and where
End starts. *Reasonable, but waiting for someone to ask*: a default property,
the area unit, the start page, Home's sections and the phone's bar. *Actions
for a Data section*: Export, erase all data and restore the default
templates. The user approved the first group and the area unit, then, from a
second list, a default movement type and the default property.

The sweep also found three things that are not settings: Activity stops at
200 movements with no way further back, a paddock's Deaths and Recently left
stop at ten even under *Always*, and the death date picker sets no locale.
Flutter's default locale should make it type dates as mm/dd/yyyy. That last
point was read from the code, not seen in a running build.

### Decided

- **Six settings, in three cards.** *Movements* holds the default movement
  type, default property and default end destination. *Tags* holds *Use
  tags* and the default tag type. *Units* holds the area unit.
- **The user dropped the start page, Home's sections and the phone's bar**
  for good. The app sets those, and they are not settings. The Data actions
  are still open.
- **Named as defaults.** The first labels were *End destination* and *New
  tags start as*. The user asked for *Default end destination* and *Default
  tag type*, and for the area unit to explain itself. Its card now says what
  it changes, and that areas are kept in hectares.
- **Turning tags off hides the ways in and nothing else.** The Tags
  destination leaves the rail, the bar and More, Home's Tagged tile goes, an
  intake asks for no tags and a mob's menu drops *Add tags*. A mob's tags are
  still asked for when its tagged head moves. Without them the ledger would
  refuse the movement or leave tags stranded. A link to a tag from Activity
  still opens its page, since every branch stays in the router and only the
  destination list is filtered.
- **With three tiles, Home shares the row between them** on wide windows,
  rather than leaving a quarter empty. A phone keeps two columns, where three
  would cut "Ready to sell" short.
- **The default tag type is greyed out while tags are off**, and kept for
  when they come back. A replacement tag still starts as the type of the tag
  it replaces.
- **The default end destination can be any end state**, died included,
  though deaths have their own shortcut. It is meatworks to begin with, as
  before. The default movement type is move, as before, and only covers the
  four kinds the form records.
- **The default property applies only where the form would ask**, from Home
  or Activity. From a property or paddock the form already knows which. A
  default that no longer has paddocks, or has been removed, falls back to
  asking, so the setting can't leave the form stuck. It is chosen with a
  `SearchPicker`, as properties are everywhere else.
- **Clearing it is one tap.** The user asked for an easy way back to *Ask
  each time* and for the field to look searchable. Offered a separate search
  view as well, they kept the same field. `SearchPicker` gained `optional`,
  which keeps the hint saying what nothing means always visible and puts a
  clear button beside the arrow while something is chosen, and `searchIcon`.
  Only this setting uses them so far. *Ages into* in the class editor is
  still cleared by emptying it.
- **Areas are stored in hectares whatever the unit**, shown to one decimal
  place and converted on entry, so switching units changes nothing recorded.
  Only creating a paddock asks for an area. There is no edit form yet.

### A bug found on the way

A render of the default property caught a `SearchPicker` bug. A value chosen
before the list had loaded never showed its name, so the field read *Ask each
time* beside a clear button. The movement form loads its lists before
drawing, so it never hit this, but the Settings page draws first. The picker
now fills in the name when the entry arrives.

### Verification

319 tests, up from 293. New ones cover the six settings' defaults,
persistence and fallbacks, the area conversion both ways, the Settings page's
new controls, and each setting's effect:

- Tags gone from the rail, the bar and More, and back again; a tag's page
  still reached by its link; no tag field on an intake, but a tagged mob's
  tags still offered on a move; no *Add tags*;
- NLIS or Other ID in the tag field;
- the form opening on the chosen type, and on the default property from Home
  but not from a paddock, nor once the property has no paddocks;
- End opening on the chosen destination;
- acres on a paddock and its card, following a change, and a paddock entered
  in acres stored in hectares;
- the picker's clear button, its arrow beside it, its search icon, and a
  value chosen before its list has loaded.

Three Settings page tests changed to scroll to controls now below the fold.

Throwaway renders with the bundled Roboto showed the Settings page at 360 and
1200 dp, the Movements card on a phone, and the default property empty and
chosen. They were deleted afterwards. `flutter build web` passed.

### Open

- Not tried in a running build or on a phone.
- A paddock's area cannot be edited, in either unit.
- The three findings above: Activity's 200, the paddock's ten, and the date
  picker's locale. All three were fixed the same day.
- The Data actions, not taken up: Export, erase all data, and restore default
  templates.

## 2026-11-15 — Settings, and how long ended stock stays visible

### What prompted it

The user started on the Settings item of Phase 2. The specification has one
setting: "configurable end-state duration, how long sold cattle sort of stick
around in the app". Stock is counted by class, so sold head leaves its
paddock's count the moment it is recorded. What "sticks around" is only what
the app chooses to keep showing, so the question was which places that is.

### Decided

- **The duration governs four places**, all chosen by the user: Home's
  totals of what came and went, which were a fixed 30 days; a paddock's
  Deaths, which listed the latest ten however old; the Tags list, which kept a
  sold or dead animal's tag greyed out forever; and a new *Recently left*
  section on each paddock, for stock sold, sent to the meatworks, lost or
  otherwise ended. Activity is the ledger and always shows everything.
- **Presets or a custom length.** The user asked for 7, 30 and 90 days, a
  year and always, plus a custom number of days, weeks, months or years. 30
  days is the default because it is what Home already showed. A custom
  length in use is listed beside the presets until another is chosen.
- **A stretch is whole local days, today the last**, as Home's 30 days were.
  Weeks are seven days each; months and years are calendar ones, and a month
  back from the 31st stops at the end of a shorter month.
- **Two more settings came in the same round**, both the user's choice: the
  theme (system, light or dark), and the Templates page keeping *Group by
  animal* and its sort, which the 2026-11-09 entry left for Settings. The
  Developer page's theme override went, so there is one control and it is
  kept.
- **Remembering the Templates view is a toggle.** It was first built to
  always remember. The user then asked for a setting, and chose a toggle
  over Settings picking the grouping and sort itself, or a default the page
  falls back to. It is on to begin with, as it already behaved. Turning it
  off forgets the stored view, so turning it back on starts from the
  defaults rather than a view left from before.
- **Settings are a table, not `shared_preferences`.** Drift is already on all
  six targets, runs in memory in tests, and will travel with export and sync.
  A row's id is the setting's name, not a UUID, so two devices that set the
  same one will meet in one row rather than two. Schema v5 adds the table and
  discards nothing.
- **`AppSettings` hangs off the repository**, read once at launch before the
  first frame so the app opens in the chosen theme, kept in memory, each
  change written through. Every page that has the repository has it, so tests
  needed no new scope. Pages listen to it, so a change shows at once on a
  page already open.
- **A tag on its own page still says how it left.** The Tags list hides only
  tags whose animal ended before the cutoff, says how many and that a search
  finds them, and a search looks through every tag. Cancelled and replaced
  tags are not ended stock, so they stay listed.
- **The developer reset keeps settings.** It resets the farm, not the
  person's preferences.

### Verification

293 tests, up from 261. New ones cover each unit's start and the month-end
clamp, labels, the stored code read back and bad codes refused, settings
kept for the next launch in one row each, Home's totals and title following
the setting while open, Deaths and Recently left in and out of the window,
under always and after a change while open, the Tags list hiding, counting,
searching and restoring, the Templates view coming back on a fresh
repository or not when the toggle is off, the toggle forgetting the stored
view, the developer reset keeping settings, the Settings page's list,
custom dialog, cancel, toggle, theme and More on a phone, and a v4 farm
reaching v5 untouched. Five existing tests changed with the new wording,
parameters and destination.

A throwaway render with the bundled Roboto showed Settings at 360 and 1200
dp, the custom dialog on a phone, and the sample farm's paddocks and Tags
under six weeks. It caught *System* breaking over two lines on a phone, so
the theme buttons dropped their check mark and show the choice by fill. A
widget test caught the unit list overflowing a 320 dp dialog. The render was
deleted afterwards, and came before the Templates toggle, which has only
been seen in widget tests. `flutter build web` passed.

### Open

- Not yet tried in a running build or on a phone, and not restarted to see
  the settings kept outside tests.
- A paddock's and the Tags list's cutoff moves on at their next rebuild after
  midnight. Only Home has a midnight timer.
- Whether the end-state duration should also apply anywhere Activity is
  filtered, if Activity ever gains filters.
- Export, the last Phase 2 item.
- *One animal or many* (Phase 5) could later be another row in the same table.

## 2026-11-15 — One breadcrumb trail on every page

### What prompted it

With Home in place, the user asked for the page titles to become one
breadcrumb system across the board, with icons. Before this, there were three
kinds of title:
- the shell's bar named the destination, with no icon;
- Properties drew breadcrumbs on a wide window, and a back arrow and the
  current name on a narrow one;
- Tags showed *Tags*, or a back arrow and the tag number, and no trail.

### Decided

- **Every trail starts at Home**, the user's choice over starting at the
  destination: *Home › Activity*, *Home › Tags › 999 000000000001*.
- **A phone shows the page alone**, also the user's choice, over keeping the
  parent beside it or scrolling the whole trail sideways. A back arrow shows
  below a destination's top. Home and the destination are each a tap away in
  the bottom bar, so a top-level page has none. The full trail shows wherever
  the bar is wider than compact, `usesFullTrail`, measured on the bar, which
  spans the content area as the panes do.
- **One widget, `TrailBar`**, for every page. A `Crumb` is an icon, a label
  widget (so a browser's crumb can watch a name) and a path. The router builds
  a flat destination's trail from its `AppDestination`, so a crumb's icon and
  label are the rail's. The Properties and Tags browsers take the trail to
  their destination and add their tiers: a property by `home_work`, as on its
  card, a paddock by `grass`, a tag by `sell`. `AdaptiveScaffold` takes the
  bar it is given rather than titling one itself, and `showAppBar` and the
  unused `actions` are gone.
- **Where a trail is short of room, the steps before the page give way
  first**, the widest first, each down to 96 px, which leaves its icon and a
  few letters. Only then does the page's own crumb shorten. A row of
  `Flexible`s gives every crumb an equal share and doesn't pass on what a short
  one leaves, so *Home* would keep room it doesn't need while the page's own
  name was cut. `_RenderTrail` measures each crumb and finds the one width cap
  that fits the ancestors into the room left. A test that swaps in equal
  shares fails.
- **A crumb keeps its place as it turns into a link**: a link and the current
  page share their inset and content, as the old Properties breadcrumbs did,
  and that test still passes. The current page's icon is in the primary
  colour, the steps before it muted.
- **The back arrow pops where it can**, and otherwise goes to the crumb
  above, as both browsers did for deep links. That logic now lives once, in
  `TrailBar`.

### Verification

257 tests, up from 248. New ones cover the full trail and its links, a phone
showing the page alone, back from a deep link, no back arrow at a
destination's top, which crumb gives way, no overflow down to 320 dp, every
destination's trail starting at Home, each step's icon, and Home in a trail
going home. Three shell tests now pass the shell a bar. A throwaway render
with real fonts showed a paddock's trail at 1900, 1000, 700 and 360 dp, and
Activity and a tag at 1000 and 1300. At 700, *Home* and *North Flat* stayed
whole while *Properties* and *Riverbend Downs* shortened.

### Open

- The user then tried Home and the trail in a running build, which closes
  that item for this entry and the Home entries below it. None of it has
  been tried on a phone: the five-slot bar, the back arrow and page alone,
  and Home's layout, with the search pickers and dragging from earlier.

## 2026-11-15 — Home on a new install

### What happened

The user opened a fresh install in Chrome and found Home almost blank: the
whole-page *No properties yet* prompt that Properties uses, centred in the
content area. They wanted to see what Home will hold even before anything is
recorded.

Home now draws every section whatever the data:
- the head on hand reads 0, *across every property, once stock is recorded*;
- the four figures read 0;
- Ready to sell is always shown, and says to mark a mob from its paddock. It
  was hidden when empty, which the entry below decided. A section that comes
  and goes also left its figure with nowhere to scroll to, so that figure can
  now always be tapped;
- Properties holds a *No properties yet* card with *Create a property*, the
  same first step as before, now in the place the property cards will fill;
- Livestock and Recent activity say what will appear in them;
- Last 30 days shows its lines with dashes, as it already did.

*Record movement* still waits for a paddock, since the form has nothing to
offer before one exists. `FirstRun` went back to being private to the
Properties page, its only user again.

### Verification

248 tests: one replaced (the figure that couldn't be tapped), one added (an
empty install with no overflow from 320 to 1900 dp). The new-install test
checks every section heading and empty line, and that *Create a property*
opens its dialog. A throwaway render of an empty install at 1920 dp in dark,
as in the user's screenshot, and 360 dp in light showed every section. It also
showed the Ready to sell line centred out of line with the others, since its
column centred short children. It is stretched now.

## 2026-11-15 — Home's two loose ends

### What happened

The user asked for both small gaps left open in the entry below.

**The Ready to sell figure had nowhere to go.** It now scrolls its section
into view with `Scrollable.ensureVisible`, on a key the section carries. On a
wide window, where the section already sits beside the figures, it doesn't
need to move. With nothing ready to sell there is no section, and the figure
can't be tapped.

**The last 30 days never moved on by themselves.** The watch fires only when
the data changes, so a Home left open overnight kept yesterday's window. Two
changes:
- The window is now whole local days, today the last of 30, starting at
  midnight 29 days back. Before, it was 30 × 24 hours back from the moment
  of the query, so the first day was cut part way through.
- Home sets a timer for a second past the next local midnight and watches
  the overview afresh when it fires. `StreamBuilder` keeps the last figures
  while the new watch starts, so nothing flickers. The timer is cancelled on
  dispose.

Both `HomePage` and `watchOverview` take an optional `clock` in place of
`DateTime.now`, so a test can pass midnight without waiting for it.

### Verification

248 tests, up from 244. A test with the clock just before and just after
midnight shows an intake from 9 February counted on 10 March and gone on
11 March. A page test passes the timer and sees *Brought in* go back to a
dash while the head on hand stays. Removing the timer's callback fails that
test, and removing the figure's `onTap` fails the scrolling one.
`flutter build web` passed.

### Open

- Still not clicked through in a running build or on a phone.

## 2026-11-15 — Home, the page the app opens on

### What prompted it

With Properties, Activity, Tags and Templates all built, the user asked for a
homepage as the default route: a high-level view of everything going on that
looks good, is easy to read, and leads to the pages where the work is done.
Until now `/` only redirected to Properties.

### Decided

- **Sections, chosen by the user.** The total head on hand, four figures
  (properties, paddocks, head ready to sell, tags in use), the mobs ready to
  sell, a card per property, the head in each class, the last 30 days, and
  recent activity. They turned down a getting-started checklist for a new
  install. With no properties, Home shows the same *Create a property*
  prompt as Properties.
- **Five slots in the phone's bar**: Home, Properties, Activity, Tags, More.
  The other option was to move Tags under More. Measured in the bundled Roboto
  Medium, "Properties" needs 60.8 dp and a slot at 320 dp is 64.
  `bottom_bar_labels_test.dart` now checks five labels, and they fit.
- **Home's icon is a dashboard, not a house.** A house beside Properties'
  `home_work` would read as the same place.
- **Unknown addresses land on Home**, the new default, rather than
  Properties.
- **One watch, still derived.** `watchOverview` runs the same balance query
  as the paddock tier for every paddock, groups the paddocks under their live
  properties, and folds the totals, per-class sums, ready-to-sell mobs and
  head per animal from those. Nothing new is stored. `_assemble` was split so
  both share the rows-to-mobs step. It also reads the label tables, so a
  rename in the template editor reaches an open Home, and a test checks that.
- **The last 30 days are by when things happened**, `occurred_at`, not by
  when they were entered. Brought in, to the meatworks, sold and died always
  show; lost and other only once they happen. The window is worked out each
  time the watch fires, so a Home left open for days does not move it on
  until something changes.
- **Livestock by class is a meter list in one hue**: the class with its
  animal, the exact figure, and an 8 px bar against the largest class
  beneath. `primary` on `surfaceContainerHighest`, so there is no palette to
  tune, and the bar is hidden from screen readers since the figure says it.
- **One large figure.** The total uses `displayLarge` and scales down to fit
  rather than wrapping. A six-figure herd at 320 dp wrapped, and the overflow
  test caught the per-animal line beside it running 3 px over. The count per
  animal shows only once two animals have head, since one animal's share says
  nothing.
- **Layout follows `contentColumns` of the content area**: one column, then
  two from 840 dp, then three from 1600 dp. The figures sit two across on a
  phone and four elsewhere, a new `tileColumns`. Property cards reuse
  `PropertyCard`, made public along with `FirstRun`.

### Verification

244 tests, up from 224. New ones cover the overview's totals, sums across
properties, ready-to-sell mobs, the 30-day window (a 40-day-old intake is left
out), a class rename reaching the stream, every section on screen, Ready to
sell hiding when empty, the count updating after a movement, each link landing
on the right destination, and no overflow from 320 to 1900 dp. Seven existing
tests moved with the new first slot.

A throwaway widget test rendered Home on the sample farm through the real
shell and theme, with the bundled Roboto and the SDK's icon font, at 360, 1000
and 1900 dp in light and dark. It was deleted afterwards. With
`debugDisableShadows` on, as `flutter_test` sets it, every card and the action
button draw a solid black outline. Turning it off showed them as they are. The
arrows in activity entries draw as missing glyphs in these renders because
Roboto has no `→` and tests have no fallback font. The app has a fallback.
`flutter build web` passed.

### Open

- Not yet clicked through in a running build or on a phone. The links are
  covered by routed widget tests only.
- Whether the 30-day window should be a setting, alongside the end-state
  duration Settings is meant to hold.
- The Ready to sell tile has nowhere to go. Its section on the same page lists
  the mobs.

## 2026-11-15 — Pickers in a plain dropdown's text, and loose ends

### What happened

Two items from the last entry's Open list, then a decision on a third.

**The picker's text.** In the same form, picker entries looked bolder than a
plain dropdown's. Measuring the styles showed the weight was the same, Medium,
in both. The size was not:
- a plain `DropdownButton` uses the theme's `titleMedium`, 16 px, for its
  entries, its chosen value and its hint;
- `DropdownMenu` draws its entries in Material's menu text, `labelLarge`,
  14 px with a tighter line, and Medium at the smaller size reads heavier;
- the picker's field is a text field, so its value and hint were in
  `bodyLarge`, Regular with wider spacing.

Entries (`a9fb698`), then the value and hint, now use `titleMedium`. A
`textStyle` on the field carries to the hint too, and the hint keeps the M3
hint colour, so it needed no style of its own. The first version set one, and
removing it failed no test, which is how it showed up as redundant.

**The other session's repro.** `test/zz_repro_test.dart` was deleted at the
user's request. It was never committed.

### Decided

- **Pickers match plain dropdowns throughout**, in their entries, their chosen
  value and their hint, so the two kinds read alike in one form. Text typed
  into a picker is Medium too, since it is the same field.
- **Template order stays an order and nothing more.** The last two entries
  left open whether it should also decide which templates a property uses.
  The user is happy with it as it is, so that is no longer open.

### Verification

224 tests. One test opens a plain dropdown and a picker side by side and
compares their entries, chosen values and hints: size, weight, letter spacing
and line height. Removing the entry style fails it, and so does removing the
field's. A render of the End form showed "North Flat" in a picker and
"meatworks" in the plain Destination dropdown in the same text.
`flutter build web` passed, and CI run 43680527585 passed on all six targets
for `a9fb698`.

### Open

- Try the pickers and dragging on a phone: the keyboard on tap, where the menu
  goes with the keyboard up, and scrolling while a card is held.
- Settings, in a session of their own.
- Export.

## 2026-11-15 — Searching long lists, and every mob shown with its animal

### What prompted it

The user picked up three of the open items: the formatting commit (its own
entry, below), animal icons on mobs, and what a template's drag handle should
do while the page is sorted some other way. On seeing icons on paddock cards,
they asked for them in the movement form's Mob list too. A screenshot of that
list then raised the real question, how it overflows and when it scrolls, with
the class list in mind as templates are added.

Flutter's dropdown source gives the rules. Each entry is 48 px. The menu grows
until it comes within 48 px of the top or bottom of the window, then scrolls.
It is measured against the whole window, not the dialog, so it spills past a
dialog's edges. Four templates already list 13 classes, twins included, and
twenty would list over 60 that differ by a word. The user chose search over
two dropdowns, template and then class, and then asked for it wherever else
it made sense.

### Decided

- **A drag handle that can't drag is greyed out, not hidden, and says why.**
  "Set sorting to Custom Order to drag and drop" shows on hover, long press or
  tap. While a search is typed it says "Clear the search to drag and drop"
  instead. This is the user's call over letting a drag switch the sort back.
  The menu's Move earlier and later stay hidden, since a menu item can't say
  why it is off.
- **Sort options are in title case**, at the user's request. Only the sort
  menu, which they named. Other menus are unchanged.
- **Every mob and every class in a list is led by its animal**, on paddock
  cards, mob tiles and in every picker, through one widget, `ClassAnimal`,
  which names the animal on hover or long press. The icon shows even where a
  property runs only one animal, so a mob looks the same wherever it appears.
- **`SearchPicker` is built on Flutter's own `DropdownMenu`**, not on a dialog
  or bottom sheet of our own. It brings keyboard handling, highlighting and
  the menu's placement. Ours adds:
  - matching every typed word, in any order, against the label and an extra
    `alsoFoundBy` text: a class's animal, a property's PIC;
  - Enter taking the first match;
  - a 360 px menu, about seven entries with the eighth cut through, so the
    list plainly scrolls;
  - entries keyed by their position, so no value can be confused with the
    menu's own null for "no choice".
- **Typing on a phone too.** `DropdownMenu` only lets you choose on phones by
  default. Search was the point, so tapping a picker there brings up the
  keyboard. That is a trade-off to watch.
- **The field never disagrees with the form.** Editing a chosen label unchooses
  it, and typing another label exactly chooses that one. The field's text is
  reset only when the form itself changes the value, as Age does when it
  preselects where a class ages into.
- **Lists that grow search; short fixed lists don't.** Property, paddocks, mob
  and class use the picker. Destination, tag reasons and tag scheme stay plain
  dropdowns. CLAUDE.md now says so, under Forms.
- **Ages into in the class editor has no "Nothing" entry.** An empty field
  means nothing, and its hint says so.

### Dead ends and bugs

- The first icon test tapped the dropdown's hint, which is offstage, and then
  found menu items among the copies a `DropdownButton` keeps offstage for
  sizing. It passed without opening the menu, so it was rewritten to choose
  items and check the field.
- The first picker, for classes only, reset its text whenever its value
  changed. Typing over a chosen class reported null, and the picker then
  cleared the field to match, wiping what was typed. Generalising it brought
  this to light. The test that should have caught it checked the value but
  not the text, and now checks both.
- `late T? _reported = widget.value` runs on first read, which was in
  `didUpdateWidget`, so it read the new value and saw no change. It is set in
  `initState` now.
- The movement form ignored a property being unchosen. While the property was
  a plain dropdown, that could never happen; with typing it can, and the form
  went on holding the old property and its paddocks.

### Verification

223 tests. Each of these was removed in turn, and a test failed every time:
- word matching in any order;
- finding by animal;
- Enter taking the top match;
- unchoosing on edit;
- keeping the typed text;
- the menu height;
- the property being cleared;
- the icon in the Mob and Class fields.

Renders with Roboto in the dark theme showed:
- the class list open, narrowed to "feed" at 1000 px and to "hei" at 420 px;
- a filled Move form, its chosen mob led by a sheep;
- nine paddocks narrowed to the four Flats on a phone;
- greyed handles under Name (A–Z).

`flutter build web` passed.

### Noticed

- **Another session was working in the same tree.** `test/zz_repro_test.dart`
  appeared, and probed whether typing still narrows after the menu is closed
  with its arrow. It imports `ClassPicker`, which this work replaced, so it
  no longer compiles. The same steps against `SearchPicker` narrow correctly.
  It is left uncommitted for whoever wrote it.
- `DropdownMenu` draws its entries in the Material menu style, a little bolder
  than a `DropdownButton`'s.

### Open

- Try the pickers on a phone: the keyboard on tap, and where the menu goes
  with the keyboard up.
- Whether the menu entries should match the plain dropdowns' weight.
- Delete `test/zz_repro_test.dart`, or point it at `SearchPicker`.
- Dragging still hasn't been tried in the running app.

## 2026-11-15 — Formatted with the 3.47.9 formatter

### What happened

`ce2feba` reformats the five files the Flutter 3.47.9 formatter lays out
differently: `livestock_repository.dart`, `repository_scope.dart`,
`activity_page.dart`, `paddock_page.dart` and `movement_dialog.dart`. Nothing
else changed, and `dart format --set-exit-if-changed .` now passes on the
whole repo. Every change since has formatted cleanly, without putting
untouched lines back by hand.

### Decided

- **A commit of its own**, so it holds only layout and blame can see past it.
- **No changelog entry.** Nothing observable changes.

## 2026-11-15 — Templates and classes in an order of their own

### What prompted it

Templates and classes both had a sort order, which the seeding set and nothing
could change. A new class always went to the end of its template, and a new
template after the others. That order is more than cosmetic: through
`StockClass.compare` it decides where mobs sit on a paddock page and how the
movement form lists classes.

The first pass added Move up and Move down to each class's menu. The user then
asked for drag and drop, for classes within a card and for whole templates. The
default sort was to reflect the order the user had set.

### Decided

- **Custom order is the default sort, and first in its menu.** It is the order
  `templates()` already returns. The other sorts still break ties with it.
  This reverses the 2026-11-09 call to drop "Default order" for Most head. That
  was right while the order couldn't be changed, and stopped being right once
  it could.
- **Templates move only in Custom order, and only while nothing is searched
  for.** Under any other sort, a dropped card would land in a place the page
  doesn't show. With a search, the cards between two that show are hidden. So
  the handles and menu steps disappear rather than doing something
  surprising. Grouped by animal, a template moves only among its own animal's,
  since the groups come from the animal and can't be crossed.
- **A dropped card takes the place of the one beneath it**, the cards between
  shifting along. The cards are of uneven height in a grid, so they don't
  slide aside live, as a list's rows do: moving one would move what is under
  the pointer, and the order would flicker. The target gets an outline, and
  the card being dragged dims where it was.
- **Classes use `ReorderableListView`**, whose rows do slide aside, nested in
  each card. Only a template's own classes are in it. The ready-to-sell twins
  are listed after it, in their classes' order, since a twin's place follows
  from its class.
- **A handle beside each ⋮, not a long press.** Dragging from anywhere on a
  card would fight scrolling on a phone, and a long press can't be discovered.
  The handle goes at the trailing end, so the class inset the user set on
  2026-11-09 is untouched.
- **The menu steps stay**, as Move earlier and later for templates and Move up
  and down for classes, for anyone who can't drag: keyboard and screen reader
  users.
- **The page scrolls while a card is held near either end**, using Flutter's
  `EdgeDraggingAutoScroller`, the one its reorderable lists use. Without it, a
  phone couldn't drag Breeder below Fats.
- **The repository takes the whole order** (`reorderTemplates`,
  `reorderClasses`), rather than moves. It refuses an order that leaves a live
  row out or names another, which is what an order taken from a stale view
  would do. Twins take their class's number, retired twins included, so one
  restored comes back in its place.
- **A drop shows at once.** The page keeps the dropped order until the
  database reports a new list, so the card doesn't snap back for the frames in
  between.

### Verification

210 tests. They drag a card into place both ways, and refuse a sheep card among
cattle while grouped but not after. Others cover the menu steps, where handles
show, scrolling while held, and dragging a class with its twin following. For
the repository, they check orders and refuse bad ones. With the same-animal
rule removed, its test fails, and with auto-scroll removed, its test fails. The
first repository test passed even with twins not following their class, since
its twins ended up in their original order anyway, so it was rewritten until
they couldn't. `flutter build web` passed.

Renders with Roboto and real shadows showed the handles at 400 px and
1000 px, a card lifted where it was picked up with its old place dimmed, and a
dragged class leaving a gap. The drop target's outline showed only from a
second frame on, because Material animates a change of shape.

CI run 43675969457 passed on all six targets for `0d44a34`.

### Noticed

`dart format`, now the one from Flutter 3.47.9, lays out several older files
differently, among them `repository_scope.dart`, `paddock_page.dart` and two
queries in the repository. Formatting the edited files kept reflowing those
untouched spots, so they were put back each time to keep the diff to the
change.

### Open

- Not yet dragged in the running app with a mouse or a finger. That needs
  trying, most of all on a phone, for the handles and scrolling while held.
- A commit of formatting alone would end the reflow noise for every later
  change.
- Templates still can't move while the page is sorted or searched. If that
  proves annoying, a drag there could switch back to Custom order first.
- Template order is ordering only. It doesn't yet decide anything else, such
  as which templates a property uses.

## 2026-11-15 — Ubuntu CI runners pinned to 24.04

### What happened

The 2026-11-09 runs carried GitHub's notice that `ubuntu-latest` began moving
to Ubuntu 26 on 2026-10-19. Analyze and test, Linux, Android and Web all ran on
that label. They passed, but a label that moves underneath the workflow can
fail a build with nothing in the repo having changed. `e5ffd7a` pins all four
to `ubuntu-24.04`. Windows and macOS keep their `-latest` labels, which carried
no notice.

### Decided

- **Pinned now, not after a failure.** The cost is one line per job and a
  deliberate bump later. The alternative is debugging a red build caused by a
  runner change.
- **No changelog entry.** Nothing in the app changes.

### Verification

CI run 43672065492 passed on all six targets. The Ubuntu notice is gone from
its annotations; only the macOS arm64 queue warning remains.

### Open

- Moving to Ubuntu 26 is now a decision to make, not something that happens
  on its own. GitHub retires runner images on its own schedule, so 24.04 will
  eventually need bumping too.

## 2026-11-09 — Templates by animal, with search, sorting and a grid

### What prompted it

Straight after the editor landed, the user asked for five things on the
Templates page:

- a responsive grid of cards;
- a type of livestock (cattle, sheep and so on) given to each template when it
  is created;
- an icon for each template, from its animal;
- search by template name and class;
- grouping by animal or not, and sorting options.

Once those were built, the user tried the page and asked for changes, a few at
a time:

- pill-shaped search and chips, and class rows inset from the card's edges;
- one height and one outline for the search and its chips, with nothing
  moving as their states change, and the search icon set in further;
- grouping on and the most head first by default, *Default order* dropped,
  and *Oldest first* added;
- the search shared with the Tags page, no hover tint on the chips, and the
  licences shown on About;
- the toolbar stacked whenever its search hint wouldn't fit.

### Decided

- **The animal is a fixed list, stored on the template.** `Species` holds
  cattle, sheep, goat, pig, horse, alpaca, deer, poultry and other. Those are
  NLIS's four species, then the others an Australian property is likely to
  run, with *other* as the way out. A fixed list is what gives every animal an
  icon.
  - The values are stored by name, so they are only ever added to.
- **A new template has to be given its animal.** Nothing is preselected, so
  cattle is never assumed by accident. "Choose an animal" blocks the dialog,
  but the field is only unfilled, so it doesn't show red.
  - The animal can be changed later in the same dialog, which replaced Rename
    and the extensions to `promptForName` made for it. Those were reverted.
- **v4 adds a column and keeps everything.** The existing rows are the four
  cattle defaults, so a default of `cattle` is simply correct. The no-users
  rule allows discarding data, but there was nothing to discard. The local
  Linux database was already at v3 from this morning, so folding the column
  into v3 would have stranded it.
- **The icons are IconOven's, drawn from their path data.** Material Icons has
  no cow, sheep, goat or pig. These were compared:
  - Material Design Icons (Pictogrammers) has a cow, sheep, pig and horse, but
    no goat. Its Flutter package also reads every glyph from one map, which
    would likely keep icon tree-shaking from trimming its 1.3 MB font.
  - Monochrome Noto Emoji has every animal, but as detailed emoji drawings,
    small and busy at 24 dp.
  - IconOven (MIT, Appic Marketing LLC) has a cow, sheep, goat, pig, horse,
    llama, deer and chicken in one stroke style on a 24 grid, close to
    Material's outlined icons.

  `SpeciesIcon` paints their SVG path data with a small parser. That avoids a
  new dependency and a font build, and adding an animal is a paste. The
  strokes are drawn at 1.75 rather than IconOven's 1.5. Side by side with
  `home_work_outlined` and `sell_outlined`, 1.5 looked faint and 2.0 filled in
  the faces. The licence ships in `assets/icons/` and is registered beside
  Roboto's.
- **The grid is a `CardGrid` in `shell/`.** A new `WindowSizeClass.cardColumns`
  gives 1, 2, 2, 3 and 4 columns across the size classes, measured on the
  content area as the breakpoint rule requires. Template cards hold a short
  list, so they stay readable narrower than `contentColumns` assumes.
  - Cards in a row share one height, so their Add class buttons line up.
  - `IntrinsicHeight` was the first attempt, and failed: `ListTile` leaves its
    vertical padding out of its intrinsic height, so wrapped class rows
    overflowed.
  - `CardGrid`'s rows lay each card out, then again at least as tall as the
    tallest. The second pass is a minimum, not a tight height. A child laid
    out tight becomes its own relayout boundary. When a search swapped one
    card's content for a taller one, it relaid itself out at the old height
    and overflowed. The search test caught it.
- **Search reads a template's name and its classes' own words**: breed, kind,
  age band and "ready to sell". "Ages into" text is not searched, since it
  names another template's class.
  - Every word must be found somewhere in the template, so "feeders heifers"
    finds Feeders.
  - Matches are picked out with the tertiary container colour.
  - A matching template shows all its classes. Hiding the rest would make a
    template look smaller than it is.
- **Groups keep the list's order** (cattle, sheep, goats…), whatever the sort.
  The sort applies within each group, so groups don't jump about as the sort
  changes. A search leaves out a group it empties.
- **Sorting** offers most and fewest head, name both ways, and newest and
  oldest first. Ties fall back to the order the templates were added in, since
  `List.sort` isn't stable.
- **Grouped, with the most head first, is how the page opens.** The user chose
  both after trying the page. The first version opened ungrouped, in a
  "Default order" (the order templates were added in), with no "Oldest first",
  which would have matched it. Taking the default out of the menu made room
  for "Oldest first". The added order still decides ties, so a new farm with
  no stock sees Breeder, Backgrounders, Feeders and Fats.
- **Then the toolbar became pills, and the classes moved inside their
  header.** The user asked for this after a first look.
  - The search keeps the app's outlined field, but with a corner radius past
    half its height, so it stays round at any height. The two chips take
    `StadiumBorder`.
  - **All three share one height and one outline.** The height is a touch
    target, 48 px, or 40 px at desktop density. A chip can't be given a
    height, so its vertical padding is worked out from that one.
    The chips take the field's outline: `outline` at rest, `onSurface` on
    hover, and 2 px `primary` when focused, or while the sort menu is open.
    Selected, *Group by animal* keeps its outline as well as its fill.
  - **Neither chip changes size with its state**, so nothing beside it moves.
    *Group by animal* swaps a groups icon for a check, instead of a check
    appearing. The sort label sits in an `IndexedStack` of every choice, as
    wide as the longest. Three Flutter details had to be worked round:
    - a chip pads its content by its outline's width, so a 2 px focus outline
      would grow it. Its outline is drawn outside instead, and its box is 2 px
      smaller to make up for it;
    - Material 3 icon buttons ignore the theme's density, so the clear button
      grew the field from 40 to 48 px when it appeared, until it was given the
      theme's;
    - the chip padding assumes a label line of 20.02 px, and the engine lays
      out 20, so the chips can come out 0.02 px short. That can't be seen.
    A test checks the heights at both densities, and that no control moves
    through grouping, every sort and a search. Put back, the old chips fail it.
  - The search icon sits 16 px in, as far as the hint sits from it.
  - A card's class rows sit 16 px inside its header at both ends. At the start
    that lines them up with Add class's icon, so the button reads as the last
    line of the list. At the end, their ⋮ sits as far inside the template's ⋮
    as the class names sit inside its avatar.
- **Then the search and its chips became shared.** `shell/pill_controls.dart`
  holds `PillSearchField`, `PillChips` and `pillOutline`, and the Tags search
  uses the field too, so the two pages' searches match.
  - Hovering a chip no longer tints it, so hover changes only the outline, as
    on the field. A chip drops its hover tint once it has any `color`, so
    `PillChips` gives one that always resolves to nothing, and the chip's own
    colours still apply.
- **The toolbar stacks whenever the hint won't fit beside the chips.** At a
  700 px window the hint had read "Search templates and …". `PillToolbar` now
  measures the hint, with the search icon and its insets, against the room the
  chips leave, and puts the search above them when it falls short. This
  replaced stacking on phone widths only, and an earlier try at stacking for
  the whole medium size class, which also stacked 1000 px windows where the
  row fits. The hint never changes, so typing never moves the chips. A test
  sweeps 300 to 1200 px, checking the hint is whole wherever the chips sit
  beside it.
- **About has a Licences entry**, which opens Flutter's licence page with the
  Roboto and IconOven licences and the packages'. Flutter titles that page
  "Licenses"; changing it would take a localisations override.

### Verification

Analyze clean, and all 201 tests pass at the end of the session. They include a
v3→v4 data-integrity test, which checks every template comes through as cattle, a soft-deleted one
among them. `flutter build web` succeeded.

The local Linux database was backed up at v3 as `livestock.v3-backup.sqlite`
and opened by the release build. It came up at v4 with:

- the four templates in order, each `cattle`;
- the thirteen classes, the property and the paddock unchanged;
- clean integrity and foreign-key checks.

A throwaway widget test rendered the page through the real shell, with the
bundled Roboto and the SDK's icon font. It covered:

- a phone, default and searching;
- the new-template dialog;
- a tablet;
- 1440 px, grouped and with the sort menu open;
- 1920 px in the dark theme, grouped and searching.

They looked as intended. At 1440 px the content area is in the expanded class,
so two columns. The 1920 px window shows four.

The pills and insets were rendered the same way: on a phone, also with text at
130%; at 700 px; at 1440 px in both densities; and at 1920 px in the dark
theme. Later renders covered each outline state (at rest, hovered, focused,
the sort menu open, keyboard focus), chips hovered without a tint, the About
card and licence page, and windows of 640, 700, 760 and 1000 px. 640 and 700
stack the toolbar; 760 and 1000 keep it in a row with the whole hint.

The new tests were each checked against the code they guard: with the old
chips put back, the old hover tint, or the toolbar kept in a row whatever its
width, each fails.

One check misled for a while. The first width sweep of the toolbar never found
the chips beside the search, and the test hunting for that width looped until
the run timed out. The test window was 800 px, and the test font draws each
glyph as a square, so the hint measured far wider than in Roboto. The sweep
now runs to 1200 px in a 1200 px window, and the hunt stops there.

All of today's checks ran on Flutter 3.47.9, which had been installed outside
the session while CI still pinned 3.44.9. The pin, `CLAUDE.md` and the README
followed in their own commit, with the lockfile's SDK-pinned packages. That
closes the upgrade left open on 2026-08-19.

### Committed

Four commits on `main`, all pushed:

- `9cdb2b2`: the real templates, ready to sell, deaths and the editor (the
  entry below), with everything above up to the default sort. The two rounds
  shared files throughout, so they went in together rather than as an
  intermediate state never tested on its own.
- `61675af`: Flutter 3.47.9 in CI, `CLAUDE.md` and the README, with the
  lockfile.
- `329d9a1`: the shared search, the hover fix, Licences and the stacking
  toolbar.
- `ec800eb`: the user's `analysis_options.yaml`, which keeps `build/` and the
  platform folders out of analysis.

CI passed on all six targets for both pushes: run 42622336211, the first on
3.47.9, and run 42625004392. GitHub noted that `ubuntu-latest` began moving to
Ubuntu 26 on 2026-10-19, and the jobs on it passed regardless.

### Open

- Grouping and sorting reset when the app restarts. They last for the session,
  since the shell keeps each destination alive. Keeping them belongs with
  Settings.
- The animal icons appear only on the Templates page. Mobs and paddock cards
  could carry them too, once a property runs more than one animal.
- None of this has been seen on a real phone, on Windows or on an Apple
  platform; CI only builds them.
- This resolves the stretched template cards left open this morning.

## 2026-11-09 — Real templates, ready to sell, deaths, and editing them

### What prompted it

Phase 2 opened with the stakeholder's list of default templates. It replaces
the provisional Beef and Dairy placeholder:

- **Breeder:** cows, calves and weaners.
- **Backgrounders:** steers and heifers.
- **Feeders:** steers and heifers, plus "a section to note down what's
  suitable to sell".
- **Fats:** bullocks and cows, plus "a section to note down what to sell".

Every template also needed "a section to be able to record deaths". The editor,
the first of Phase 2's three items, came in the same round. Settings and export
come later.

### Decided

- **Ready to sell is a twin class, not a note.** Three shapes went to the user:
  a count and note on a mob, a free-text note, or a class to draft head into.
  The user chose the class, with one twin per sellable class, so steers and
  heifers stay apart among the stock ready to sell.
  - Marking is a class change within the paddock, as ageing is. So what is
    ready to sell comes out of the ledger like every other count, and selling
    it is an ordinary end.
  - A note would have gone stale as soon as anything moved.
- **It is a movement kind of its own.** `readyToSell` has an age's row shape,
  so the balance fold and tag carrying needed nothing new.
  - Reusing `age` would have shown a clock in Activity, beside
    "Steers (Feeders) → Steers (Feeders) · ready to sell".
  - `record` accepts it only within one paddock, between a class and its twin.
  - Age's target list leaves twins out, so marking always goes through the
    mob's shortcut and is always this kind.
- **Deaths get a shortcut on every mob, and a section on every paddock.** A
  death was already an end into died.
  - The shortcut opens the movement form locked to that one job, starting at
    one head, with the date found and a cause or note. Locking the form rather
    than writing a new dialog kept the mob, head and tag rules in one place.
  - A past date records at the end of that day, after anything else recorded
    for it.
  - The form refuses a date before a chosen tag's last movement, which `record`
    would reject.
- **A class is named with its template**, as in *Steers (Feeders)*.
  Backgrounders and Feeders both have steers, and Breeder and Fats both have
  cows.
  - The user chose this over distinct default names ("Feeder steers"), since
    the editor lets anyone repeat a name.
  - `StockClass` carries a class with its template, and its `label` is the one
    place a class is spelled out.
- **The old templates are replaced, not kept.** The first plan retired Beef and
  Dairy while keeping the stock in them, with stable ids for reconciling the
  built-ins on every launch. The user stopped it: nobody uses the app yet, so
  nothing in the existing databases needs carrying forward.
  - The v3 migration clears movements and tags and recreates the template
    tables in their new shape. Properties and paddocks stay.
  - Every movement names a class, so the ledger could not outlive the classes.
  - The launch-time seed then fills the empty table from the new list.
  - `CLAUDE.md` now says a migration may discard data until the app has real
    users.
- **Age bands are optional**, since the real list has none. The table was being
  recreated anyway, so making the column nullable cost nothing.
- **The ageing chains are a proposal, and stay editable.** Calves age into
  weaners. Backgrounder steers and heifers age into feeder steers and heifers.
  Weaners split by sex, so they have no default.
- **Edits are guarded where they would strand head.**
  - A template or class can't be removed while head stands in it or in its
    twin.
  - Removing a class clears any chain that points at it. The Age form would
    otherwise preselect a class its dropdown doesn't list, and
    `DropdownButtonFormField` asserts on that.
  - Turning ready to sell off and on again restores the same twin, history and
    all.
  - Template names must differ, since every label brackets one.
- **An edit shows everywhere at once.** Watches that show classes now also read
  `livestock_classes` and `templates`. `watchActivity` became a custom select
  so it could, with the same signature.
- **Templates stays under More on a phone.** Editing templates is a setup task,
  and the bar is tight at 320 dp.

### Verification

Analyze clean, 181 tests passing, up from 147. `flutter build web` succeeded.

The local Linux database was at v2, with Beef, Dairy, one property and one
paddock. It was backed up beside itself as `livestock.v2-backup.sqlite`, then
opened by the release build. It came up at v3 with:

- the four new templates in order, with thirteen classes (four of them twins);
- no movements or tags;
- clean integrity and foreign-key checks;
- the property and paddock rows unchanged.

A throwaway widget test then rendered the new screens on the sample farm, with
the bundled Roboto and the SDK's icon font. It covered:

- Templates at phone and desktop width, and the class dialog;
- two paddocks with their menus and Deaths sections;
- both shortcuts;
- Activity;
- three panes on a wide window.

They looked as intended.

### Open

- Settings (how long ended stock stays visible) and export, the rest of
  Phase 2.
- Templates and classes can't be reordered. A new one goes last.
- Nothing totals what is ready to sell across a property.
- The general movement form still records the time it is saved. Only Record
  death asks for a date.
- A property can't choose its templates: every form offers every class.
- Each device seeds the templates with its own fresh ids, which sync will have
  to reconcile.
- On a wide window the template cards stretch the full width, as Activity's
  rows do.
- The web upgrade from v2 was not tried. Neither was the running Linux build's
  interface, beyond opening it to upgrade the database.

## 2026-11-01 — Breadcrumbs that stay put

### What happened

A crumb jumped as it turned from the current page into a link. Measured with
the app's theme and the bundled Roboto, the text is the same size either way,
22 pt and the same width. The jump was the link's 8 px of button padding,
which the plain crumb didn't have. Both now share one horizontal inset, and a
test walks all three tiers checking that each crumb keeps its rect.

### Decided

- **The inset goes on the plain crumb, not off the link.** The link needs its
  padding for the hover and press highlight. The title now starts 8 px in.
- **Desktop density turned out not to matter.** The theme's adaptive density
  tightens buttons on desktop, but the shift measured the same on Linux and
  Android.

### Open

- A link is still drawn in the muted onSurfaceVariant colour and the current
  crumb in onSurface. That change is deliberate, but it may be what read as a
  change of size.

## 2026-11-01 — An action button for every column of Properties

### What happened

Side by side, the Properties tiers showed only the deepest tier's action
button, so adding a property while a paddock was open meant backing out to it
first. Each tier now always shows its own button, and since every tier is its
own `Scaffold`, each lands in the bottom-right corner of its own column. The
`primary` flag that chose the one button is gone; it had no other use.

### Decided

- **No hero tags on action buttons.** Several floating buttons on one route
  share the default hero tag, which throws on the next navigation. Each button
  belongs to its pane, not the route, so it has nothing to fly to. On a phone
  the buttons now slide with their page rather than holding still between tiers.

### Open

- A 360-wide list pane holds the labelled pill and its grid already leaves room
  beneath for it, but neither has been looked at on a real wide window yet.

## 2026-11-01 — Action buttons: a circle on a phone, a pill elsewhere

### What happened

On a phone the labelled *Record movement* button covered a good part of the
page. The four floating actions (Add property, Add paddock, Record movement on
a paddock and on Activity) now go through one `ActionButton` in `lib/shell/`.
On a compact window it is a circle that opens into the labelled pill while
hovered or long-pressed; wider windows show the pill throughout.

### Decided

- **Keyed off the window, not the pane.** Two panes side by side on an
  expanded window are each narrow, but there is room for a label there, and a
  tablet dropping it would read as a phone layout.
- **One theme shape, `StadiumBorder`, for both forms.** A stadium on a square
  is a circle, so no per-form shape is needed. The stock extended FAB also
  snaps between its forms rather than animating, so the label's width is
  animated by hand; closed, equal padding round the icon makes it 56 square.
- **Long press instead of a tooltip.** A tooltip would repeat the label the
  hover already reveals. On touch, which never hovers, a long press opens the
  pill instead; the icon carries the label for screen readers while closed.
- **Hover and hold tracked apart, and a pointer cancel closes it.** Two bugs,
  both reproduced in tests before fixing: a mouse held over the open pill
  closed it on release, and a long press the system takes over (a pulled-down
  shade, a call) ends in a cancel, which `onLongPressEnd` never reports, so
  the pill stayed open.

### Open

- Not yet looked at on a real phone or browser; covered only by widget tests.
- `dart format` on this toolchain reflows several files the repo has committed
  in another style, so a project-wide format would touch unrelated code.

## 2026-11-01 — Roboto bundled for Linux

### What happened

The Linux build looked different from the web build, and from one Linux host
to the next. Flutter's Linux text theme (`Typography.blackHelsinki`) asks for
Roboto, then Ubuntu, Adwaita Sans, Cantarell, DejaVu Sans, Liberation Sans and
Arial. Ubuntu 24.04 ships no Roboto, so the app drew in Ubuntu; Fedora would
give Adwaita Sans or Cantarell, a minimal install DejaVu.

Regular, Medium and Bold (the 400 and 500 of the M3 type scale, and the one
`FontWeight.bold`) are copied from the SDK's `material_fonts` cache into
`assets/fonts/`, with its Apache 2.0 licence, which is registered with
`LicenseRegistry`. The bottom-bar fit test now loads the bundled Medium rather
than the SDK's copy, so it measures what ships, and no longer needs
`FLUTTER_ROOT`.

### Decided

- **Bundled under the family name `Roboto`, not set in the theme.** Bundled
  fonts are looked up before system ones, so every platform whose default
  already asks for Roboto (Linux, Android, web) gets this copy, while Windows
  (Segoe UI) and Apple platforms (San Francisco) keep their own. Setting
  `fontFamily` in `buildTheme` would have made every target identical, at the
  cost of looking foreign on Windows and Apple. The user chose the fallback.
- **Web stops fetching Roboto from Google Fonts.** Its engine adds the CDN copy
  only when the font manifest has no Roboto. It still fetches Noto from there
  for glyphs Roboto lacks, such as emoji.
- About 515 KB added to every bundle, Windows and Apple ones included, which
  never draw it.

Checked through the built `FontManifest.json` for Linux and web, and by eye in
the running Linux release build on Ubuntu 24.04, which drew in Roboto.

### Open

- Not yet seen on Windows or Apple platforms, where it should change nothing.

## 2026-11-01 — Blockers above the buttons, wrong fields in red

### What happened

This closes the stacking item left open below, though not quite as reported.
Measured with the real Roboto font, "Enter a head count" fits beside Cancel at
360 dp with 38 dp to spare. It does too in Ubuntu, which the Linux build falls
back to on a host without Roboto, and is only 3 dp wider. What did stack at
360 dp were the three longest blockers ("Pick a different destination
paddock" and two others). At 320 dp most of them stacked, and the longest
wrapped onto two lines inside a 40 dp button and ran out of it. The earlier
screenshot's window probably had less than 360 dp of content, but that was
not confirmed.

### Decisions

- **The reason moved out of the button.** `FormDialog` takes a `blocker`,
  shown in a line above the buttons, and it disables the action. The button
  keeps "Record", so its width no longer depends on what the form is missing.
  Shortening the labels was rejected: any text in the button can grow.
- **Wrong fields are red, empty ones are not.** The user asked for the field
  behind a blockage to be highlighted like focus, in red. A fresh movement
  form is already blocked on "Enter a head count", so marking every blocking
  field would open forms in red. The user chose to mark only wrong values.
  Marking empty fields after they have been visited was the other option,
  rejected as state to track for little gain. The rule is in `CLAUDE.md`.
- **Material's error state, not a hand-drawn border.** `wrongField`, an empty
  widget passed as `InputDecoration.error`, turns the outline and label red
  through the theme, as `errorText` already does on TagField and the Replace
  dialog. It hides a field's helper text while it is wrong. For Head, that
  helper is the count the blocker already names.
- **More tags than head marks both fields**, since either can be the mistake.
- **Add tags with nothing entered reads "Record tags"** rather than "Record 0
  tags".

### Open

- The dialog grows by one line when blocked and shrinks when it is not, which
  moves the buttons slightly as the last field is filled in.
- Cancel tag still disables its button without a blocker. Its reason
  dropdown's hint says "Choose a reason", so it was left alone.
- Still not looked at on a device.

---

## 2026-11-01 — Room for the bar's labels

### What happened

This closes the label-wrapping item left open below. A `NavigationBar` divides
its width equally, so a 360 dp phone gave each of six debug destinations 60 dp,
and "Properties" needs 61. Release builds, with five, had 72 dp and only just
fitted, so a 320 dp screen or a narrow browser tab would still wrap.

### Decisions

- **Fewer destinations, not smaller labels.** At compact width the bar holds
  Properties, Activity and Tags, and a More item opens a sheet of the rest.
  That leaves 80 dp a slot at 320 dp. Material caps the bar at five
  destinations anyway. The rejected options were shorter labels (a few dp,
  and "Properties" is the right word), `FittedBox` (labels of different
  sizes), labels on the selected item only (it still wraps), and an app bar
  overflow menu (the Properties and Tags browsers draw their own bars, so each
  would need a copy).
- **Templates went under More with About and Developer**, being read-only for
  now. Which destinations go there is a `secondary` flag on `AppDestination`,
  set in the router, so the shell does only the layout.
- **Labels truncate rather than wrap**, as a backstop for large text. The bar
  clamps text scale at 1.3, which can still overrun a slot. Setting
  `labelTextStyle` replaces the M3 default, so its colours are repeated.
- **The test that said six destinations fit was wrong.** It checked only for a
  layout exception, and widget tests draw every glyph as a full square, so it
  could not see a wrap. `test/bottom_bar_labels_test.dart` loads the SDK's
  Roboto Medium, the font `labelMedium` uses, and measures every real label
  at 320 dp.

### Open

- The dialog buttons stacking at 360 dp, from the entry below, is untouched.
- Not yet looked at on a device.

---

## 2026-11-01 — The dialogs, seen

### What happened

The entry below left the dialogs unchecked by eye. A throwaway driver booted
the real Linux build on an in-memory sample farm, tapped through each dialog
with synthesized pointer events, and screenshotted the window at desktop and
phone widths. Everything looked as intended except the movement form, where
two problems showed.

### Decisions

- **Movement kinds became icons alone.** At phone width the four segment
  labels broke letter by letter, since the dialog leaves about 40 pixels less
  than the bottom sheet did. Dropping the icons and keeping the words was the
  other option. The user chose icons, and tooltips keep the names. The
  selected segment no longer swaps its icon for a tick, which had hidden the
  Move icon entirely and was part of why it looked wrong.
- **Age is a clock turning forward** (`Icons.update`), not a cake. The clock
  with the arrow turning back is `Icons.history`, already Activity's in the
  navigation.
- **The placeholder bug predated all of this.** Every dropdown in the form
  showed its empty-list message as its hint, so an unchosen *Mob* claimed the
  paddock was empty. It had been there since the ledger landed on 2026-09-25,
  and no test looked at a hint before a choice. One does now.

### Open

- At 360 pixels the dialog's buttons stack, because a disabled action's
  label, such as "Enter a head count", is too long to sit beside Cancel.
- The bottom navigation's labels wrap at phone width ("Properti/es").

## 2026-10-25 — One dialog for every form

### What prompted it

The user wanted the movement form centred on screen rather than docked to the
bottom, keeping the way it flew up. Add tags followed, and then the question
widened: the app had two bottom sheets and five `AlertDialog`s, no two quite
alike, and the user asked for one style across them all.

### Decisions

- **Rise from the bottom, rest in the middle.** The route slides the whole page
  up from one screen height down, not just the dialog. Sliding the dialog by
  its own height would start it from just below where it ends, which reads as a
  nudge rather than a rise.
- **A title, a body and an actions row, everywhere.** Two layouts were on the
  table: the standard Material dialog with Cancel beside the main button, or the
  old sheets' full-width button with a close × in the corner. The user chose
  the actions row. It brought back a visible way out of Record movement and
  Add tags, which had lost theirs with the drag handle and were left with only
  a tap outside or Escape.
- **A disabled button still says why.** The sheets put what was missing in the
  button's label ("Enter head") rather than leaving it greyed and silent.
  `FormDialog` keeps that, so any form can do it.
- **Dismiss labels stay specific where they need to.** "Cancel" beside "Cancel
  tag" is ambiguous, so that dialog keeps "Keep tag". Replace keeps "Back".
- **Outlined fields come from the theme.** Every field but the new property and
  paddock ones already set an outline border by hand. The theme now sets it
  once, and the per-field copies are gone.
- **One width.** 560 at most, Material's dialog maximum. The name dialog is
  wider than it was, since `AlertDialog` used to size it to its fields.

The files and functions that still said "sheet" were renamed to say "dialog".

### Open

- Not yet checked by eye on a running build. The tests cover behaviour, not
  how the rise looks or whether 560 suits a phone in landscape.
- Swipe-down to dismiss went with the sheets. Nobody has asked for it back.

## 2026-10-25 — Record movement from Activity

### What prompted it

The entry below left one thing open. Once *Add paddock* took over the property
page's button, the only way to record a movement was to open a paddock first.
The user asked for *Record movement* on Activity too.

### Decisions

- **The form asks for the property itself.** The movement form was always
  opened with a property, because a movement stays inside one property. Its
  paddocks are the only ones it offers. Activity covers every property, so
  opened without one, the form now begins with a *Property* list. The other
  choice was asking for the property in a separate dialog first, which adds a
  step and is no clearer.
- **Only properties with paddocks are offered.** One with none has nothing to
  record against. When only one property has paddocks it is chosen already,
  which is the usual case on a single farm.
- **Activity shows the button only once there is a paddock.** It reads the
  property summaries, which already give each property's paddock count.
- **Changing property clears the paddocks chosen.** A paddock from the old
  property would otherwise stay selected, and the movement would land in the
  property the user had just moved away from. A test switches property
  mid-form to hold this.

### Open

Nothing new. The form still has no way to move livestock between properties,
and nobody has asked for one yet.

---

## 2026-10-25 — Add paddock is the property page's button

### What prompted it

A report that a property could not get a second paddock. Its action button read
*Add paddock* only while the property had none, then became *Record movement*.
Adding more fell to a bare `+` in the app bar, which on a wide window sits above
the detail pane, a long way from the list it adds to. Nobody found it.

### Decisions

- **The button follows the tier, not the paddock count.** The user wants the
  floating button kept, but it should do whatever the page on screen is for. A
  property page is a list of paddocks, so it adds one. An open paddock is where
  livestock stands, so it records a movement. That was already how the paddock
  page worked, so only the property page changed.
- **The app-bar `+` is gone.** It only duplicated the button.
- **A first attempt was rejected.** It put an *Add paddock* button under the
  paddock grid and kept *Record movement* on the floating button. The user
  wanted the floating button's style, just the right one on each page.

### Open

A property page no longer offers *Record movement*, so recording one means
opening a paddock first. Nothing else opens the movement form. If that proves
a step too many, Activity is the obvious second home for it.

---

## 2026-10-24 — Optional tag tracking

### What prompted it

A request to record tag numbers on movements — mostly NLIS, sometimes another
identifier — for high-value animals, or for anyone who wants that much detail:
adding tags, moving them, cancelling them.

That reopens, partway, the first decision of 2026-09-25: livestock is tracked as
head counts by class, not as individual animals. It still is. Tags are an
overlay on the counts — a tagged animal is one of its mob's head — so a mob can
be untagged, partly tagged or fully tagged, and no count depends on a tag. A
farm that never records one sees no difference beyond an optional field.

### Decisions

Four were put to the user, and all went the recommended way:

- **One identifier per animal.** Each recorded tag stands for one animal, NLIS
  or otherwise. Recording an NLIS tag and a management tag for the same beast
  would leave tag counts uncheckable against head counts.
- **Strict.** A movement out of a mob must name enough of its tagged animals
  that the untagged head can cover the rest, or tag locations would go stale.
  Moving a whole mob takes every tag without asking. It is the tag version of
  refusing a negative count.
- **A Tags destination**, with search and a page per tag, rather than reaching
  tags only through their paddock.
- **Tag-only events start from what they concern**: Add tags on a mob, Replace
  and Cancel on the tag. The movement form keeps its four kinds and gains an
  optional Tags field.

The rest followed from the ledger:

- **Where a tag is, is derived.** `movement_tags` links each movement to the
  tags it touched, with a role — added, carried or removed — and a tag is
  wherever its latest link left it, found with `ROW_NUMBER()` over the links.
  Nothing stores a tag's paddock. Unlike a head count this depends on order, so
  `record` refuses to date a movement before a tag's latest event.
- **Tag events are movements.** Tagging animals in place, replacing a tag and
  cancelling one are a fifth `MovementKind`, `tag`, whose from and to are the
  same mob. It nets to zero in the balance fold, as ageing does on a paddock's
  total, and Activity and paddock histories show it with no extra plumbing. A
  replacement is one tag removed and one added in the same event, which is all
  that links old to new.
- **The repository decides roles from numbers**: a tag standing in the source
  mob is carried, one standing nowhere is added, one standing elsewhere is
  refused. The three refusals now share a sealed `LedgerConflict`, naming them
  as what an admin will arbitrate once sync exists.
- **`LivestockTags`, not `Tags`.** `flutter_test` exports a `Tags` class — the
  test annotation — so a table of that name would be ambiguous in any test
  that used it. Same precedent as `LivestockClasses`.
- **NLIS numbers are checked**: a 16-character NLIS ID or a 15-digit RFID, with
  whitespace removed. Anything else is refused under NLIS and can be recorded
  as Other ID.
- **Readers in keyboard mode already work**, on every target and with no plugin:
  they type the number and press Enter. The tag field is multi-line for that
  reason — a single-line `TextField` strips the newlines from a pasted column of
  numbers before any formatter sees them, gluing them into one bad number.
- **The sample farm's tags use ISO 11784's test-transponder code**, 999, so they
  cannot be a real device's number.

### One tag control per kind

The first version gave all four kinds the same field: type or scan a number,
with the source mob's tags as chips beside it. After trying it, the user asked
for each kind to get the control that suits it, since each does one thing
with tags:

- **Intake only adds.** It keeps the typed field, now with a count of the tags
  to add and a Clear, for checking a run of scans against the head.
- **Move and age only select** from the mob. A scan, or the last few digits of
  a number, selects its tag and never deselects it, so a beast scanned twice
  stays chosen. Part of a number narrows the list; a number that matches no
  tag, or more than one, is reported and cleared so the next scan starts
  clean. There is a Select all, and when the mob has no tags the form shows
  nothing for them.
- **End only removes**, which is the same selection under "Tags to remove". The
  data does not change: the tag is carried to the end state, as before, and its
  page says "Sold" or "Died", not "Cancelled".

The form therefore no longer adds a tag on a move. To tag animals as they
move, add the tags on the mob first. `record` still accepts that case.
Switching between intake and the other kinds clears the chosen tags, since an
intake's typed numbers would otherwise ride along invisibly on a move.

### The first migration

The schema went from 1 to 2. Databases exist in the field now — the web build
on Vercel among them — so this was the first migration that mattered, and it is
set up with drift's `make-migrations`: a snapshot per version in
`drift_schemas/`, a generated `stepByStep` helper, and generated tests that an
upgraded database matches a fresh one and that v1 rows survive. The v1 snapshot
had to be taken before `tables.dart` changed, which CLAUDE.md now says.
`createTable` leaves out indexes; the generated schema test would have caught
that.

### Verification

Analyze clean, 124 tests passing, up from 66. `flutter build web` succeeded.

The local Linux database, still at v1 with a property, a paddock and the seeded
templates, was backed up and then opened by the release build. It came up at
v2 with both tables and their indexes, integrity and foreign-key checks clean,
and all fifteen v1 rows byte-identical. The backup sits beside it as
`livestock.v1-backup.sqlite`.

On the web, the release build's Tags screen rendered its empty state, which runs
the window-function query, so the WASM SQLite has window functions. A debug
build in headless Chrome was then seeded and driven through the Tags list, two
tag pages, Activity and a paddock: tags where they should be, a replacement
linked both ways, Check ledger consistent. One fix came of it: links in the tag
page's header were drawn smaller than the words around them, because a
`WidgetSpan` takes the ambient `DefaultTextStyle`, not the `Text.rich` style.

The August capture recipe no longer works as written: `--virtual-time-budget`
leaves the page blank now that `main` awaits the database before `runApp`.
Driving Chrome over its DevTools protocol, with a real-time wait, does.

### Open

- **Nothing reports to the NLIS database.** Moves between PICs, deaths and
  replacements are what it wants, and the ledger now holds them; reporting is
  not built.
- An NLIS ID and the RFID of the same device are two different tags here.
  Matching them needs the NLIS database.
- Camera scanning, and Bluetooth readers that are not in keyboard mode.
- Two devices recording the same new number offline will each create a tag row.
  The unique index will refuse the second at merge, which is where sync will
  have to reconcile them.
- No bulk cancel, no "move this animal" from its tag page, and nothing yet about
  the animal itself — name, sire, date of birth — for the high-value ones.
- On a wide window, opening a tag draws the list again beside it. The search
  carries over in the address (`?q=`); the scroll position does not.
- In the movement form, the Mob and To paddock dropdowns show their empty-state
  hint ("This paddock is empty", "No paddocks yet") whenever nothing is
  selected, even when there are options. It predates this change and was
  noticed while checking it on the web.
- Several existing files differ from what the current `dart format` produces.
  This change left those lines alone rather than mixing a reformat into it.

---

## 2026-10-03 — Persistent shell, list-detail panes and URLs

On a PC, opening a property and then a paddock felt nothing like a website.
Each tier was a full-screen `MaterialPageRoute` on the root navigator, so the
rail disappeared, there was no sense of where you were, the URL never changed,
and a short list stretched across a wide window. The width-only layout rule held
for the shell but the drill-down ignored it, because a push is the phone idiom
at every width. Fixed all three together, since they share one change: making
each tier a route.

Decisions:

- **`go_router` with `StatefulShellRoute.indexedStack`.** The shell keeps the
  rail or bottom bar, each destination keeps its own history, and the nested
  `/properties/:propertyId/paddocks/:paddockId` routes give the narrow layout its
  back stack and the browser its URLs from one definition. It is pure Dart and
  maintained by the Flutter team, so it costs no target.
- **Panes are drawn by the top page, not a nested shell.** Every tier route
  builds the same `PropertiesBrowser`, which shows the last one, two or three
  tiers by `WindowSizeClass.panes`. A nested shell that ignored its child
  navigator at wide widths was the alternative; it would have been two layout
  systems arguing. The cost is that the pages below stay mounted, which is cheap
  at three tiers. The custom route skips its transition when panes are showing,
  because the new page already draws its parents.
- **Panes key off the content area, not the window.** The extended rail takes
  256 dp, so a 1000 px window leaves about 740 dp: one pane, not a cramped two.
  Two panes therefore start at roughly 1100 px and three at roughly 1860 px of
  window. Using the window's class instead would put a 360 dp list beside a
  sub-250 dp detail at the low end of expanded.
- **Path URLs, not hash URLs.** Cleaner and more website-like. The cost is a
  host-side rewrite to `index.html`, now documented in the README.
- **Tiers open already drawn.** At first the forward transition looked like
  it wasn't playing. The zoom transition on Linux and Windows snapshots the
  incoming page's first frame, which was blank while its query ran. The tier
  route now opts out of snapshotting. On top of that, a tap waits for the next
  tier's first query results (capped at 300 ms), and the repository remembers
  each watch's last value so pages can start from it. go_router's `extra` was
  rejected: on the web it drops non-JSON values from history and logs a
  warning, and it attaches to the whole location rather than to one tier.
  Preloading uses `warm()` rather than `Stream.first`, which also waits for
  drift to cancel the subscription.
- **Deep links get a "gone" state at each tier.** An unknown property, or a
  paddock under the wrong property in a hand-edited URL, says so rather than
  crashing or showing it under the wrong parent. Unknown paths land on
  Properties.

Open:

- Only Properties drills down so far. Activity entries could link to their
  paddocks now that paddocks have addresses.
- Not yet checked by hand in a running build: window resizing across the
  breakpoints, browser back, and refresh on a deep link. The widget tests cover
  the same paths at fixed widths.

---

## 2026-10-02 — Developer mode

Platform was a developer's screen sitting in every user's navigation, and there
was no way to reset data, populate a realistic farm or see an error without a
debugger attached. Added a **Developer** destination that exists only in debug
builds, with Platform folded in as its first tab.

Decisions:

- **The gate is `kDebugMode`, behind one const (`devMode`).** "Only me, in
  development" maps exactly onto `flutter run`; release builds go to everyone
  else. Because it is const, the compiler drops every developer widget from
  release and profile output — checked by grepping the Linux `libapp.so` and the
  web `main.dart.js` for Developer strings after a release build. A
  `--dart-define` opt-in was considered and left out until there is a need to
  inspect a release build on a device.
- **Platform moves rather than gets duplicated.** Release navigation is now
  Properties, Activity, Templates, About. The changelog's versioning policy
  relied on Platform showing the version in a screenshot, so About now carries a
  one-line build identity (platform · version+build · mode) instead.
- **Wipe hard-deletes.** It is a developer reset of local data, not a domain
  operation, so it does not contradict soft deletes or the append-only ledger.
  It reseeds the built-in templates afterwards.
- **Seed goes through `record`.** The sample farm obeys the same ledger rules as
  real use, so it cannot produce a state the app could not reach itself.
- **The ledger check lives in the repository** (`negativeBalances`), not in dev
  code: it is the same conflict an admin will have to arbitrate after sync.
- **Simulated width narrows the real constraints** in `MaterialApp.builder`
  rather than faking a device, so layout still keys off width alone. Presets
  wider than the actual window are disabled.

Open:

- Removed `docs/proof/`. Its screenshots came from release builds, which no
  longer have the platform screen, and the set was only ever two of six
  targets. Proof now means running a debug build and opening Developer →
  Platform; if release captures are ever wanted again, that is the case for a
  `--dart-define` opt-in.
- The performance overlay draws nothing on web — a Flutter limitation, noted in
  the UI.
- The Display and Log tabs were exercised by tests and analysis, not yet driven
  by hand on each target.

---

## 2026-10-02 — Skrog marks authorship only

Swept the project for mentions of Skrog and settled a rule: the name stays
where it identifies who made the app, and nowhere else. That keeps the
`com.skrog` application ID on all six targets, the copyright and company fields,
and the `skrog56` repository links. Everything else lost it — the database name
(`skrog_livestock` → `livestock`), the About title and README heading (now the
display name, Property Management App), the package and web descriptions, and
the sample property used as a hint and test fixture (now Riverbend Downs).

The database could be renamed without a migration because persistence has not
yet shipped in a release; no installed build holds a `skrog_livestock` file.

Left alone: the 0.1.0 changelog entry, which is a released record, and earlier
journal entries, which describe work as it happened.

---

## 2026-09-25 — Properties become the top tier

The paddock screen was built as though there were one property. The dropdown in
its header admitted otherwise but buried it: a second property was reachable
only by noticing that the title had become a menu, and nothing above paddock
level had a place to live.

The screen is now three tiers, each drilling into the next — properties, the
paddocks of one property, then one paddock's livestock. The navigation
destination is renamed to match, since the top tier is what it lands on.

Each tier answers a different question, which is what makes the split worth the
extra screens rather than merely tidier:

- **Properties** — where is the herd, across the business. Paddock count and
  total head per property.
- **Property** — how is one place stocked. The paddock cards that used to be
  the whole screen, unchanged.
- **Paddock** — what is actually standing here, mob by mob with its age band,
  and how it got here. The last part is the ledger filtered to one paddock,
  which cost one `where` clause: the same table that serves the Activity view
  serves a paddock's own history.

Two consequences worth recording:

- Drilling down pushes full-screen routes on the root navigator, so the
  navigation rail is not visible inside a property or paddock. That is the
  conventional pattern and back works everywhere, but on a wide desktop window
  a list-detail pane would use the space better. Deferred — it is a layout
  change against the same three widgets, and the width-based breakpoints are
  already there to drive it.
- `pumpPage` in `test/support.dart` now puts `RepositoryScope` **above**
  `MaterialApp`, as the real app does. Pushed routes build from the navigator,
  so a scope inside the home page's body is invisible to them, and every
  drill-down test would have failed on a missing repository rather than on
  anything real.

The movement sheet gained an optional origin paddock, so recording from inside
a paddock starts with that paddock already chosen. Properties gained an
optional PIC field at creation, which the schema already had a column for.

Still open: the specification's "Priorities:" heading remains blank, so what
follows this — template editor, settings, export, the map — is still a guess.

---

## 2026-09-25 — The pilot becomes an application: persistence and the movement ledger

### What prompted it

A specification arrived — a stakeholder brainstorm covering paddocks and
transfers, a drawable map, admin and user roles, cattle templates with age
bands, offline sync with admin approval, activity and reporting views, and an
onboarding wizard. Its final heading, "Priorities:", was left blank.

That is a much larger app than this repo was chartered for. Four decisions were
settled before any code was written:

- **Livestock is tracked as head counts by class**, not as individual animals.
  The notes point this way throughout — "numbers in them", templates by type and
  age — and never mention ear tags or NLIS. Individual tracking would have meant
  tag scanning hardware and far more sync volume for a benefit nobody asked for.
- **No backend yet.** Roles, approvals, sync and notifications are all deferred.
  The app is single-user and local.
- **The map will be georeferenced** when it lands, not a schematic diagram.
- **First milestone is a vertical slice**: properties, paddocks, templates and
  transfers, persisted, on all six targets.

Deferring the backend defers most of the specification, so the job became
building the local model such that sync can be *added* rather than retrofitted.

### The line in the notes that decided the data model

> For aging → can do transfer within paddocks

Ageing is expressed as a transfer that does not change paddock. Follow that
through and a single movement primitive covers every event in the app: a move
changes paddock and not class, ageing changes class and not paddock, intake has
no origin, and an end state has no destination. One table, one form, one audit
trail — which is why the admin "Activity" view the notes ask for cost nothing
extra. It is the movements table, rendered.

The corollary is that **paddock counts are derived, never stored**. That was the
most consequential decision of the session and it was made for the backend that
does not exist yet: an append-only log merges trivially, so two devices
appending different movements never conflict at the row level. The only genuine
conflict is semantic — a count driven negative because two people each moved
cattle out of the same paddock while offline — which reduces the notes'
"notifications to admin for conflicts" from a general merge problem to one
well-defined check. Storing mutable counts instead would have made that
unrecoverable.

For the same reason, rows carry client-generated UUIDs and soft deletes from the
first migration. Both are nearly free now and neither can be retrofitted once
devices are syncing.

### Storage: drift, and two rejections that mattered more

The 0.1.0 entry flagged that "the usual SQLite package works on neither web nor
Linux desktop" — that is `sqflite`, which declares Android, iOS and macOS only.
`drift` declares all six and is the direct answer.

Every candidate was checked against the six-target rule before adoption, and two
obvious choices failed it:

- **`cloud_firestore` does not support Linux.** It has the best offline story of
  anything available, and choosing it would have silently cost a platform this
  project exists to prove.
- **`google_maps_flutter` supports only Android, iOS and web** — it would cost
  three. `flutter_map` is pure Dart, declares all six, and is what the map
  screen should use.

Both are the default choice in their category, which is precisely the trap. Worth
re-reading before anyone reaches for either.

One wrinkle accepted rather than fought: `drift_flutter` pulls
`sqlite3_flutter_libs`, which pub.dev marks end-of-life pending a `sqlite3` 3.x
migration. It is the drift maintainer's own pinned combination, so it is the
sanctioned path today. Revisit on the next drift upgrade.

### The `dart:io` rule needed amending, not obeying

CLAUDE.md said, flatly, "never import `dart:io`". Taken literally, drift is
unusable — its native connection reaches `dart:io`, and so does `path_provider`,
whose API returns `Directory` objects.

The rule is now stated precisely: `dart:io` may appear **only** inside a
conditional-import branch the web build cannot reach. `lib/data/connection/` is
the worked example. The original reasoning — that this is a compile-time failure,
so a runtime `kIsWeb` guard cannot save you — survives intact and is exactly why
the conditional import is the only mechanism that works.

That distinction also drove a late refactor. The database location wanted
`path_provider`, which meant the whole connection had to move behind the
conditional import rather than just a diagnostic label.

### Four things that were not obvious

- **Drift stores `DateTime` as whole unix seconds by default.** Sub-second
  precision and the UTC flag are simply lost. The ledger orders by time, so two
  movements recorded in the same second sorted arbitrarily — caught by a test
  asserting the newest entry first. `build.yaml` now sets
  `store_date_time_values_as_text`. Changing this after data exists needs a
  migration; the schema was still at version 1, so it was free.
- **The database landed in `~/Documents`.** That is drift's default, and it is a
  poor one: user-visible clutter, and Documents is commonly cloud-synced, where a
  sync client copying a live SQLite file risks corrupting it. Now overridden to
  the application support directory —
  `~/.local/share/com.skrog.propertyManagementApp/` on Linux.
- **`pumpAndSettle` hangs on any page that shows a spinner.** A
  `CircularProgressIndicator` schedules frames forever, so the tree never goes
  idle. Every page here shows one while its stream is cold. Bounded pumping
  replaces it.
- **Disposing a drift `StreamBuilder` schedules a zero-duration timer**, and
  `testWidgets` fails a body that ends with one pending. The fix has to happen
  *inside* the test body, because that check runs before `addTearDown` does —
  hence the `testPage` wrapper in `test/support.dart`.

The drift documentation also names the web worker `drift_worker.dart.js`; the
actual release asset for 2.35.0 is `drift_worker.js`. Both it and `sqlite3.wasm`
are committed under `web/` and must be re-downloaded when drift is upgraded.

### Verification

Analyze clean, 36 tests passing, up from 17. The new ones cover balance
derivation across all four movement kinds, ageing leaving a paddock total
unchanged, rejection of a movement that would go negative, and the movement form
recording end-to-end.

`flutter build web` succeeded, which is the only real check on the `dart:io`
boundary — it fails at compile time if native code leaks into shared imports.
The WASM dry run passed too.

Persistence was verified on the Linux release build rather than assumed: the app
was run, the database inspected directly with `sqlite3`, a row inserted
underneath it, and the app restarted — the seeded templates kept their original
UUIDs (so the file was read, not rewritten) and the injected row came back. A
screenshot confirmed derived counts agree with the ledger: North Ridge showing
73 after an intake of 128, a move of 30 out and 25 to meatworks.

### Open

- **The seeded templates are provisional.** The real lists of cattle types were
  promised by Alex and have not arrived. `assets/templates/default_templates.json`
  is a placeholder; replacing it is a content change.
- **"Priorities:" in the specification is still blank.** The order after this
  slice is a guess: template editor, settings and export next, then the map, then
  the backend.
- **"Better signup than email/password ???"** — the notes' own question mark.
  Still open, and deferred with the rest of the backend.
- `macos/Runner/Release.entitlements` still lacks
  `com.apple.security.network.client`. Harmless while nothing touches the
  network, but map tiles will be the first thing that does — and it fails
  silently, not loudly.
- The app has still never run on a physical Android device.

---

## 2026-08-19 — Display name across all six targets

Closes the loose end from the deployment review below: every target except iOS
was showing the raw Dart package name, `property_management_app`, in launchers,
window titles and browser tabs.

Settled on **Property Management App**, uniform everywhere. Brand-prefixed and
short-form variants were both considered — phone launchers truncate at roughly
twelve characters, so a longer name is cut off there — and the uniform name was
chosen anyway, on the grounds that one string is easier to reason about than a
per-platform split and this is still a pilot nobody is installing from a store.

### Where a display name actually lives

Seven places, and no two platforms agree:

- Android — `android:label` in the manifest.
- iOS — `CFBundleDisplayName` (already correct; `flutter create` title-cases it,
  which is why iOS was the only target that looked right) and `CFBundleName`.
- macOS — `PRODUCT_NAME` in `AppInfo.xcconfig`, which feeds `CFBundleName`.
- Linux — two literals in `my_application.cc`, one per titlebar branch.
- Windows — the `Win32Window::Create` title, plus `FileDescription` and
  `ProductName` in `Runner.rc`.
- Web — `<title>`, the `apple-mobile-web-app-title` meta tag, and both name
  fields in `manifest.json`.
- In-app — `MaterialApp.title`, which is what Android's task switcher reads.

### The one that needed care

macOS `PRODUCT_NAME` is not only the display name — it is also the `.app`
filename and the executable inside it. Changing it strands the `TEST_HOST`
paths, the product file reference and five `BuildableName` entries in the Xcode
project and scheme, which all hardcode `property_management_app.app`. Those were
updated in step; CI does not run macOS unit tests, so a stale `TEST_HOST` would
have gone unnoticed until someone did.

Executable filenames on Linux and Windows were deliberately *not* renamed.
`BINARY_NAME` is a path, and spaces in a binary name are hostile to shells and
scripts for no user-visible gain — the window title is what people read.

### Verification

Analyze clean, 17/17 tests passing. Read the name back out of built artifacts
rather than trusting the source: `aapt2 dump badging` reports
`application-label:'Property Management App'`, the web build's `<title>` and
manifest carry it, and it is present in the compiled Linux binary. macOS and
Windows rest on CI, since neither builds here.

---

## 2026-08-19 — Deployment gap, and one identifier that had to be settled now

### What prompted it

A question with a short answer: are there deployment instructions? There were
not. The README ran clone → install → run → `flutter build --release`, and CI
uploaded the results, but nothing said what happens after an artifact exists.

Looking into that turned up something with a deadline attached, which is the
part worth recording.

### The application ID was never actually unified

`flutter create` derives platform identifiers differently per target. Apple
platforms got `com.skrog.propertyManagementApp`; Android and Linux got
`com.skrog.property_management_app`, straight from the Dart package name. The
0.1.0 changelog entry claimed a single bundle ID across all six, which was true
of Apple only.

Normally cosmetic. Not here: on Android and Apple platforms the application ID
is **permanent from first publication** — changing it later means a new store
listing with no upgrade path for existing installs. So this was a free fix today
and an unfixable one after a first release.

Settled on `com.skrog.propertyManagementApp` everywhere, because it was already
in the most places and is legal in every ecosystem. Underscores were the other
candidate and were rejected: Apple documents bundle identifiers as alphanumerics,
hyphens and periods, so `property_management_app` is outside the sanctioned set
even where Xcode tolerates it. Hyphens are worse — illegal in an Android
identifier.

Android's Kotlin `namespace` was deliberately left as
`com.skrog.property_management_app`. It is the source package, tied to the
directory holding `MainActivity.kt`, and is not required to match the
`applicationId` — changing it would mean moving source for no benefit.

Verified rather than assumed: rebuilt the APK and read the ID back out with
`aapt2 dump badging`, which reports `com.skrog.propertyManagementApp`. Linux
rebuilt clean, analyze clean, 17/17 tests passing.

### What the deployment section says, and what it deliberately does not

A new "Going to production" section covers each target's channel, signing story
and packaging, plus what CI would need to become a release pipeline.

It documents the gap rather than closing it. No keystore was generated, no
signing config written, no release workflow added — those need decisions and
money that a pilot has not earned yet. The point of writing it down was to make
the cost of shipping visible, because "it builds on six platforms" reads as
much closer to shippable than it is. Deployment is six independent channels,
each with its own account, review queue and signing regime.

Two findings from that survey are worth flagging on their own:

- **Android release builds are signed with the debug keystore.** The Flutter
  template TODO is untouched, so the APK CI produces is sideload-only.
- **`macos/Runner/Release.entitlements` enables the app sandbox but not
  `com.apple.security.network.client`.** Correct today, since the pilot makes no
  network calls — but the first release build that talks to a server will fail
  silently rather than loudly. Worth remembering when storage syncing lands.

### Open

- Display name is still the Dart package name on every target — Android manifest
  label, window titles, `web/manifest.json`, macOS `PRODUCT_NAME`. Cosmetic for
  a pilot, but it is what a store listing would show.
- The build number has never moved off `+1`. Any real upload path needs it
  incrementing, most cheaply from the CI run number.

---

## 2026-08-19 — Installation instructions

### What prompted it

The README explained per-platform *build dependencies* but assumed a working
Flutter install, so a fresh clone had no path from nothing to a running app. The
dependency sections also sat under "Running it" — after the point at which they
were needed.

### What was added

An Installation section ahead of "Running it", in three steps: install the
pinned Flutter 3.44.9, clone and `flutter pub get`, then the host toolchain for
whichever targets you actually intend to build. Web needs nothing beyond Flutter
and Chrome, which is worth saying explicitly — it means the pilot can be seen
running within a minute of cloning.

Everything was checked against this machine rather than transcribed from the
original plan: Flutter at `~/development/flutter`, SDK at `~/Android/Sdk` with
`android-36` and `build-tools;36.0.0`, `jdk-dir` pinned to
`java-17-openjdk-amd64`, and `FLUTTER_VERSION: '3.44.9'` in CI.

### The gap that mattered

Android was the section that would genuinely have failed someone. It documented
the JDK 17 pin but never said how to obtain the SDK at all, and omitted
`sdkmanager --licenses` — which does not warn, it just fails the build later.

Also now stated explicitly: `flutter config --jdk-dir` is **global to a Flutter
installation, not per-repo**. Anyone following these steps changes Flutter for
every project on their machine, and that deserved to be said rather than
discovered.

### Open

- Flutter is advertising a release newer than the pinned 3.44.9. Upgrading means
  bumping `FLUTTER_VERSION` in the CI workflow in the same commit, so it stays a
  deliberate act rather than drift.

---

## 2026-08-09 — Six-platform pilot: from empty directory to all six targets green

### Goal

Decide nothing about livestock functionality; establish only whether one Flutter
codebase genuinely reaches web, desktop and mobile across every mainstream OS.
The framework choice was already settled by the sibling
`../cross-platform-application-frameworks` chooser, where Flutter is one of only
two entries covering all six targets.

### The constraint that shaped everything

Flutter compiles to native binaries, so each target needs its host OS's
toolchain. The development machine is Ubuntu 24.04 x86_64 and can build only
three of the six: web, Linux desktop and Android. Windows desktop needs a
Windows machine with Visual Studio; macOS and iOS need a Mac with Xcode. There
is no cross-compiling around this.

The plan therefore ran on two tracks — build what this box can build locally,
and stand up a CI matrix on GitHub's `windows-latest` and `macos-latest` runners
for the rest. That turned out to be the right call: it produced downloadable
artifacts for all six from a single commit.

One detail made this much easier than expected: `flutter create` generates
`ios/`, `macos/` and `windows/` scaffolding from templates **regardless of host
OS**. All six platform directories were generated on Linux, committed, and built
elsewhere untouched.

### Decisions

- **Pilot depth: shell only.** Considered a thin vertical slice with a real
  offline database, on the grounds that persistence is the riskiest
  cross-platform assumption. Decided against for now — scope stays a shell, and
  storage becomes its own pilot.
- **Public repository.** Makes all CI runners free. Private would bill macOS at
  10x and Windows at 2x; the workflow still gates builds behind `analyze` and
  cancels superseded runs either way.
- **Two dependencies only**, `device_info_plus` and `package_info_plus`, both
  verified against pub.dev as supporting all six targets. Their resolving at all
  is itself part of the proof, since each is a federated plugin with a distinct
  native implementation per platform.
- **Versioning: changelog and semver policy only.** Build-provenance injection
  (git SHA via `--dart-define`) and tag-triggered release automation were both
  considered and deferred as premature for a pilot.
- **Started at `0.1.0`, not `1.0.0`** — this is barely an alpha, and 0.x is the
  honest signal that nothing is stable. Breaking changes ride the minor slot
  while we stay there; reaching 1.0.0 will be a deliberate commitment to
  compatibility rather than a statement about how finished the app feels.

### The one rule worth carrying forward

`platform_facts.dart` contains no `dart:io` import, by design. `dart:io` does not
exist in a browser and its absence fails the **web build at compile time**, so a
runtime `if (!kIsWeb)` guard does not save you. Related trap: in a browser
`defaultTargetPlatform` reports the *host* OS — `TargetPlatform.linux` for Chrome
on Linux — and there is no `TargetPlatform.web` value, so `kIsWeb` must be tested
first or every web session is misidentified.

Both are encoded in the code and in CLAUDE.md, because either one silently costs
a platform.

### Surprises

- **`sudo` has no TTY in this environment**, including via the `!` prefix.
  `pkexec` works instead, raising a GNOME polkit dialog. Same story for GPG:
  commit signing needs the desktop pinentry prompt.
- **Installing `openjdk-17-jdk` changed the system default Java from 8 to 17**
  via `update-alternatives` auto-promotion — contrary to what the plan promised.
  Flutter is pinned independently through `flutter config --jdk-dir`, so it is
  unaffected, but other Java tooling on the machine may not be. Left as-is,
  flagged, reversible.
- **The `github-skrog` SSH alias authenticates as `skrog56`, not `skrog65`.**
  Caught by running `ssh -T` before creating anything. Worth confirming whether
  `skrog65` exists at all.

### Verification

`flutter doctor` clean. `flutter analyze` clean, 17/17 tests passing.

Built locally: web (41 MB, WASM dry-run passed), Linux desktop, Android APK
(47.8 MB). CI green on all six with artifacts uploaded — web 13 MB, Linux 9 MB,
Android 21 MB, Windows 11 MB, macOS 252 MB, iOS 6 MB.

The genuinely uncertain part was Apple: the `ios/` and `macos/` scaffolding was
template-generated on Linux and had never touched Xcode. Both compiled clean on
first contact, CocoaPods and all.

### Open

- Screenshot pack for `docs/proof/` — Linux and web done, both captured wide and
  narrow. Windows, macOS, iOS and Android outstanding; each needs its own
  hardware.

  Capturing these was fiddlier than expected. GNOME 46 denies
  `org.gnome.Shell.Screenshot` to unsandboxed callers, so the Linux app is run
  under `GDK_BACKEND=x11` and grabbed with ImageMagick `import -window` — which
  also has the virtue of capturing only the app window rather than the whole
  desktop. Headless Chrome needs `--enable-unsafe-swiftshader` or CanvasKit has
  no GPU to render through and the capture comes out blank. Both recipes are
  written down in `docs/proof/README.md`.

  First attempt captured `1.0.0+1` because the web bundle predated the version
  change — worth remembering that these artefacts embed the version, so rebuild
  before capturing.
- No Android phone attached yet, so the APK has not run on real hardware.
- System default Java is 17; revert if anything on the machine needs 8.
- **Next pilot: offline-first storage.** The likeliest thing to invalidate the
  architecture — the usual SQLite package works on neither web nor Linux
  desktop, and paddocks have no signal. Camera/QR tag scanning and GPS follow.
