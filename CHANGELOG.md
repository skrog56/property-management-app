# Changelog

All notable changes to this project are documented here.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Versioning policy

The version lives in `pubspec.yaml` as `version: <major>.<minor>.<patch>+<build>`
and is surfaced in the running app on the About screen, so any build can be
identified from a screenshot.

The project is on **0.x** — pre-alpha, nothing is stable, and anything may
change without ceremony. Under semver, 0.x explicitly carries no compatibility
promise, so while we remain here:

- **Minor** (`0.1.0` → `0.2.0`) — new capability, or any breaking change. In
  0.x, breaking changes ride the minor slot rather than the major one.
- **Patch** (`0.1.0` → `0.1.1`) — fixes and internal work with no new capability.
- **Major** stays at `0` until the data model and interfaces are ones we intend
  to keep. Moving to `1.0.0` is a deliberate commitment to compatibility, not a
  measure of how finished the app feels.
- **Build number** — the `+N` suffix. Increment on every build published to
  anyone else, even when the version is unchanged. Android uses it as
  `versionCode` and iOS as `CFBundleVersion`; both **must** increase for a store
  or TestFlight upload to be accepted.

Entries accumulate under **Unreleased** as work lands. Cutting a release means
renaming that heading to the version and date, and bumping `pubspec.yaml` in the
same commit — a deliberate act, never a side effect of another change.

## [Unreleased]

### Added

- **Skip to content.** On a window with a rail, the first stop for Tab is
  a link past the rail and the page's trail to the page itself. It shows
  only while it has the focus.
- **A mob's menu on its paddock's page has *Move…***, which opens the
  movement form on a move of the whole mob, with only where it goes left
  to choose.
- **Map.** A new destination, after Properties, shows every drawn property
  and paddock over satellite imagery or a street map, chosen under the map's
  *Layers* button; the choice is kept.
  - Each paddock shows its name and head where the map is zoomed in far
    enough to fit them, its name alone where only that fits, and each
    property its name and head above its north edge, its name alone once
    the property is narrower than that.
  - Satellite imagery carries the names of towns and localities over it,
    unless *Place names* is turned off under *Layers*.
  - **Colour paddocks by** what is in them, under *Layers*: stocked or
    empty, head, head per hectare (or per acre), days since grazed, or
    animal. Each but the first has a legend in the map's corner, which a
    tap folds away. Days since grazed counts from when a paddock was last
    emptied. Coloured by animal, a paddock's label reads "40 cattle" rather
    than "40 head". The choice is kept.
  - **The map glides** from one place to the next, zooming out to cross a
    long way and back in as it arrives, rather than jumping. It cuts
    straight there when the device asks for reduced motion, and a drag or
    pinch takes over at once. Quick presses of zoom add up.
  - **From the keyboard**, the arrow keys move the map a step, a little
    with Shift, and + and − zoom, while the map has the focus, which a ring
    around it shows once a key is pressed.
  - **Choosing from the keyboard.** Once a key is pressed, a crosshair
    sits in the middle of the map, and the card a mouse sees on hover shows
    what is under it, with *Press Space to choose*. Space or Enter chooses
    it as a click there would, property first, then the paddock in it. [
    and ] step to the shape before or after, each property then its
    paddocks, and bring it under the crosshair.
  - **The tiles' credit** sits in the map's corner, open for its first six
    seconds and then folded to an ⓘ button that opens it again. Tab reaches
    the button, and on the street map the link to OpenStreetMap's terms.
  - A scale bar sits in the map's bottom corner.
  - **Full screen**, from the map's controls, puts the app's navigation and
    header away so the map has the whole window. In a browser it takes the
    browser full screen too, and on a phone it hides the status and
    navigation bars. The same control, Esc or Back leaves it, as does
    opening a page from the map.
  - With a mouse, pointing at the map lights what a click there would
    choose, outlined in white over imagery, black over streets, and washed
    lighter, and shows its head, mobs and area in a card pinned to its
    label, a paddock's in its middle or a property's above it, which stays
    with the shape, not the pointer, as the map moves. With the label out
    of sight, the pin points at the middle of what can be seen of it.
  - A tap chooses a property or paddock, outlined in amber, a colour nothing
    else on the map uses, and shows its details: beside the map on a wide
    window, in a panel that *Hide panel*, boxed with *Full screen* at the
    top of the map's controls, slides
    away for the map's whole width, and that stays away until shown again.
    They include a link to its page and *Remove boundary*, and a
    paddock's *Record movement*, which opens the movement form with that
    paddock filled in, as its page's does. A paddock's mobs can be dragged
    onto another paddock in its property, which lights as the mob passes
    over it, to open the form with that move filled in: the mob, both
    paddocks and its whole head, each still open to change. A mouse drags
    a mob at once; a finger after a long press, so a swipe still scrolls
    the details, and on a phone the sheet steps down out of the way while
    it is dragged. Each mob there has the menu it has on its paddock's
    page, whose *Move…* opens the same move with the destination left to
    choose: the way to it from the keys. A tap
    off every shape clears the choice. A tap inside a property chooses the
    property first and the paddock under it second, so a property its
    paddocks cover edge to edge is still a tap away; once a paddock is
    chosen, a tap on another takes that paddock straight away. Until a tap
    would choose a paddock, its label is faint. A double tap or
    double-click chooses what a single one would and brings the camera to
    it, as does one on a property's name.
  - **On a narrow window the details are a sheet over the map**, which
    starts tall enough to act on, drags down to its name, property and
    head, or up to the map's whole height, and steps up with a tap on its
    top. The map keeps its whole height behind it, and its scale and the
    imagery's credit rise with the sheet so it never covers them. Drawing
    uses the same sheet. From the keyboard, Tab reaches its top, where
    Enter or Space steps it as a tap does and the arrows move it a stop up
    or down.
  - On a wide window, with nothing chosen, the panel lists every property and
    paddock and says which aren't drawn yet.
  - **The map is one page, with no bar.** Choosing, drawing and measuring
    all happen on it, and *Add* sits under its controls, so the map has
    the whole height beside the rail or above
    the bottom bar. Choosing from the panel or the search goes to it if it
    is drawn, or to its property for a paddock not yet drawn. *Show on
    map* and *Draw on map* from another page open the map at what they
    name. Back, on a phone, ends drawing or measuring, or clears what is
    chosen, before it leaves the map.
  - A property or paddock that is drawn has *Show on map* on its page.
  - **Home shows the map** in a section of its own: every drawn property
    and paddock, held still over the base chosen on the map, its paddocks
    filled stocked or empty. A tap on it, or *Open map*, opens the map.
    Until something is drawn it says where to start.
  - **Imagery already seen shows without a connection**, however long ago it
    was seen, except in a browser. While the map can't reach its imagery, a
    notice over it says so. Once it can again, anything left blank is
    fetched.
- **Drawing boundaries.** A property or paddock is drawn on the map,
  corner by corner, from *Draw boundary* or *Redraw boundary* beside its
  details, or *Draw on map* on its page while it has none.
  - **Add** on the map holds *New property*, *New paddock* and *Import
    from file…*. *New paddock* names the property it goes in, and comes
    first while something is chosen. With no property yet, *Add* draws a
    property straight away.
  - **New paddock** draws a paddock that doesn't exist yet, in the
    property of whatever is chosen, the only property, or the one asked
    for. Its name is asked for on *Save*, and its area comes from what was
    drawn.
  - **New property** draws a property that doesn't exist yet, snapping to
    the properties around it. Where it overlaps one, the overlap shows red,
    and *Save* offers to trim it back to that property's edge. Its name and
    PIC are asked for after, and nothing is made if drawing is cancelled.
  - **Drawing looks unlike browsing.** While a boundary is drawn, a banner
    across the top of the map names it and holds *Cancel* and *Save*, with
    what stops saving beneath its name, and the map is framed in the same
    colour. Every other shape becomes a thin grey guide without its label,
    and *Find a place* is put away until drawing ends. The property a
    paddock must lie within stands out from the guides, bolder, in white
    over imagery and black over streets.
  - A tap on the map adds a corner after the chosen one. A corner is chosen
    by a tap and moved by a drag, and a dot between two corners drags out a
    new one. *Undo*, *Delete corner* and *Clear* sit beside the area so far.
  - Each edge long enough on the screen shows its length, and the panel
    shows the perimeter beside the area.
  - **The area shows on the map**, inside the shape, once it has three
    corners and its edges don't cross, in the chosen area unit. It sits at
    the point deepest inside, so a bent paddock still holds it, and goes
    while the shape is too small on the screen to fit it. Measuring an
    area shows it the same way.
  - With a keyboard, Esc cancels, Enter saves, Delete removes the chosen
    corner and Ctrl+Z (⌘Z on Apple keyboards) undoes. Each button's
    tooltip names its key.
  - **Drawing needs no mouse.** Once a key is pressed, a crosshair sits in
    the middle of the map, with dashes for the edges a corner there would
    make and a ring where it would snap to. The arrow keys move the map
    under it, Space adds a corner there, [ and ] choose the corner before
    or after and bring it under the crosshair, and M moves the chosen
    corner to the crosshair. The drawing panel says so while the keyboard
    is in use. A click or tap puts the crosshair away.
  - Saving needs at least three corners and edges that don't cross.
  - **A paddock lies within its property.** A corner put or dragged near the
    property's boundary snaps onto its edge or corner, so a shared fence
    lines up. Any part of a paddock past the boundary shows in red as it is
    drawn, and saving it asks whether to widen the property to take it in or
    keep drawing. A property drawn short of its paddocks asks the same, to
    widen what was drawn around them. A paddock that doesn't meet its
    property at all can't be taken in.
  - **Paddocks don't overlap.** A corner put or dragged near another
    paddock in the same property snaps onto its edge or corner too, and a
    property's corners snap to neighbouring properties. Any part of a
    paddock over its neighbour shows in red, and saving it offers to trim
    it back to the neighbour's edge or keep drawing. One that trimming
    would cut in two, or leave around a hole, can't be trimmed.
  - **Properties don't overlap either.** A property drawn new or redrawn
    over another shows the overlap in red, and saving offers the same trim.
    A property is never widened over another to take in a paddock: that
    widening is refused, saying which property it would overlap.
  - **A paddock's area comes from its boundary**: saving one sets the area,
    and says beforehand what it will be. A property's area is its boundary's.
  - Cancel, back or a crumb asks before discarding what is drawn.
- **Measure** on the map's controls measures a distance along the points
  tapped, or the area and perimeter they enclose, and saves nothing. Points
  snap to whatever is drawn, and taps on a shape measure rather than choose
  it. *Undo*, *Clear* and *Done* sit with the reading, and Esc ends it.
  From the keyboard, Space measures from the crosshair, as drawing does.
- **Find a paddock or place.** A search over the map lists the farm's own
  properties, each with its paddocks, as soon as it is chosen, and narrows
  them as it is typed, by name, property or PIC. It also finds a
  town, road or landmark in Australia by name, nearest the view first. It
  moves the map to the one chosen. Places are searched only when asked, by
  Enter or the keyboard's search key, not as they are typed, and are listed
  below the farm's own. They come from OpenStreetMap's Nominatim and say
  so. From a keyboard, the arrow keys go through the results and Enter takes
  the one lit, and Tab goes from the field into them; Enter to search keeps
  the field's focus.
- **My location.** A map control shows where the device is, with a circle
  for how far out that may be, and goes there. The first press asks leave to
  know it; nothing is asked before, nothing is stored, and nothing is
  followed while the app is closed. If location is off or refused, it says
  so.
- **Import boundaries** from a GeoJSON, KML or KMZ file, by *Import from
  file…* under the map's *Add*. Each polygon in the file becomes a shape, under its name; a
  multipolygon's parts become one each, and holes are dropped.
  - Each shape goes to the property's boundary, an existing paddock or a new
    paddock under its name, or is left out. A shape named like a paddock or
    the property starts out going there; any other starts as a new paddock.
  - Two shapes can't go to one place, and a file whose coordinates aren't
    degrees is refused with the reason. Shapes that cross themselves are
    left out, and counted.
  - A paddock in the file that would lie past the property's boundary asks
    first, to widen the property or go back.
  - A paddock in the file that overlaps one already drawn, or one before it
    in the file, and a property boundary that overlaps another property,
    ask first, to trim them back to those edges or go back.
  - Everything chosen is written together, and the map fits the property.
- **Export.** Settings has two tabs, *Settings* and *Data*, and *Data*
  saves the farm's records as a PDF report, an Excel workbook, CSV or a JSON
  backup, starting on PDF. *Export* in the bar on Home and Activity opens it.
  - The lists are movements, stock on hand, tags, properties and paddocks,
    and templates and classes. All are ticked to begin with, and any can be
    left out.
  - An export can be narrowed to a property, then to one of its paddocks,
    and its movements to a range of days. From a paddock's history in
    Activity, it starts with that paddock and its property.
  - A JSON backup always holds everything recorded, exactly as stored,
    deleted rows and settings included.
  - The name of the file it will save shows before saving, led by the
    format's icon. Desktop and phones ask where to save; a browser downloads
    the file.
- **A paddock's whole history.** *View all* beside a paddock's Recent
  activity, which shows its latest 25, opens Activity narrowed to the
  movements in or out of that paddock. A chip at the top names it, and
  removing the chip shows everything again.
- **Settings**, under More on a phone and in the rail elsewhere. Each choice
  is kept on the device and applies at once, and is still there after a
  restart.
- **How long ended stock stays visible.** Stock that is sold, sent to the
  meatworks, dies or is lost leaves its paddock's count at once. Settings
  now sets how long it still shows: 7, 30 or 90 days, a year, always, or a
  custom number of days, weeks, months or years. It is 30 days to begin
  with. Home's totals of what came and went, a paddock's Deaths and Recently
  left, and the Tags list all follow it. Activity always keeps everything.
- **Recently left**, a section on each paddock listing the stock sold, sent to
  the meatworks, lost or otherwise ended from it, beside Deaths. It shows only
  once something has left.
- **A theme choice**: system, light or dark, in Settings.
- **Templates can remember its view.** With *Remember the view* on in
  Settings, as it is to begin with, Group by animal and the sort chosen are
  kept between launches. Turned off, Templates opens grouped by animal in
  custom order, and the view kept so far is forgotten.
- **Tags can be turned off.** With *Use tags* off in Settings, the Tags page
  leaves the navigation, Home drops its Tagged count, an intake stops asking
  for tags and a mob's menu stops offering *Add tags*. Tags already recorded
  are kept: a mob's tags are still asked for when its tagged head moves, and
  a link to a tag still opens it.
- **A default tag type**, NLIS or Other ID, in Settings, for a station whose
  tags are mostly its own.
- **A default movement type.** Settings chooses whether the movement form
  opens on intake, move, age or end. It is move to begin with, as before.
- **A default property.** Recording a movement from Home or Activity starts
  on the property chosen in Settings, rather than asking which. It is chosen
  by searching, by name or PIC, and a clear button beside it goes back to
  *Ask each time*, which is where it starts. The form also asks once that
  property has no paddocks. Recording from a property or paddock always uses
  that one.
- **A default end destination.** Settings chooses the destination the
  movement form's End opens on: the meatworks, as before, or sold, died, lost
  or other.
- **Acres.** Settings shows areas in hectares or acres, on paddock cards and
  pages, and a new paddock's area is entered in the same unit. Areas are
  still stored in hectares, so switching changes nothing recorded.
- **Home**, the page the app now opens on. It shows the head on hand across
  every property, with a count for each animal once there are two, then the
  number of properties, paddocks (and how many are empty), head ready to sell
  and tags in use. Below are the mobs ready to sell and where they stand, a
  card for each property, the head in each class with a bar against the
  largest, what was brought in, sold, sent to the meatworks or died in the
  last 30 days, and the latest movements. Each opens the page it summarises,
  and the head ready to sell scrolls to the mobs. The 30 days are whole days,
  today the last, and move on at midnight even with Home left open.
  *Record movement* is on Home as on Activity. On a new install every section
  is already there, at zero or saying what it will hold, and Properties offers
  to create the first property.

- **The real livestock templates.** Breeder (cows, calves and weaners),
  Backgrounders (steers and heifers), Feeders (steers and heifers) and Fats
  (bullocks and cows) replace the provisional Beef and Dairy lists, in that
  order. Calves age into weaners, and backgrounder steers and heifers into
  feeders.
- **Ready to sell.** Each Feeders and Fats class has a twin for its stock that
  is ready to sell, such as *Steers (Feeders) · ready to sell*. *Mark ready to
  sell* on a mob moves head into the twin without leaving the paddock, and *No
  longer ready to sell* moves them back. Both are kept in the ledger like any
  movement, so what is ready to sell is counted from it, and selling them is
  an ordinary end.
- **Record death on every mob.** It starts at one head, takes the date the
  death was found and a cause or note, and asks for the tags of tagged animals
  as an end does. Each paddock lists its deaths in a Deaths section, which has
  its own *Record death*.
- **Templates can be edited.** Add templates and change their name or
  animal, and add, edit or remove classes: a name, an optional breed and age
  band, the class it ages into, and whether it can be marked ready to sell.
  Nothing with head still in it can be removed until they are moved or aged
  out, and each class shows the head standing in it.
- **Put templates and classes in your own order.** Drag a template's card by
  its handle into another's place, or a class within its card, or move either
  a step at a time from its menu. Grouped by animal, a template moves among
  that animal's. The order sets where mobs sit on a paddock page and where
  classes appear in the movement form, and a ready-to-sell twin moves with its
  class.
- **Each template is for one animal**: cattle, sheep, goats, pigs, horses,
  alpacas, deer, poultry or other. A new template has to be given one, and its
  card shows that animal's icon. So does each mob on a paddock card and a
  paddock page, and each mob and class to choose from when recording a
  movement or editing a class. The four defaults are cattle.
- **Search as you choose.** The property, paddock, mob and class lists in
  Record movement, Record death and Mark ready to sell, and Ages into in the
  class editor, narrow as you type: every word typed must appear in what is
  listed, in any order, so "feed hei" finds Heifers (Feeders). A class or mob
  is found by its animal too, and a property by its PIC. Enter takes the first
  match. Each list shows about seven at a time and scrolls, rather than
  filling the window as a station's paddocks and templates grow. Ages into is
  cleared by emptying it. Short fixed lists, such as where stock ended up,
  are still plain dropdowns.
- **Search, group and sort templates.** The Templates page finds templates by
  their name or by any of their classes, and picks out the words that matched.
  Its cards are grouped under a heading for each animal, which can be turned
  off, and shown in their own order, or sorted by most or fewest head, by name
  either way, or newest or oldest first. Templates can be moved only in their
  own order and while nothing is searched for, as only then is it clear where
  one will land; otherwise a card's handle is greyed out, and says why. They
  sit in a grid, from one column on a phone to four on a wide screen, and the
  cards in a row share one height, so their Add class buttons line up.
- **Wrong values are outlined in red.** In Record movement and Add tags, the
  field at fault turns red: more head than the mob has, a destination that is
  the paddock being left, a class that ages into itself, a tag already
  recorded elsewhere, a typed tag not yet added, more tags than head. A field
  that is only empty stays as it is, so a new form does not open in red.
- **Record movement from Activity.** Activity has the same *Record movement*
  button as an open paddock, shown once some property has a paddock. Opened
  from there, the form asks which property first, and chooses it already when
  only one has paddocks.

- **Tag numbers on movements, for those who want them.** An intake, move, age
  or end state can name the tags of the animals in it: NLIS, as the
  16-character NLIS ID or the 15-digit RFID, or any other identifier. Each tag
  is one of its mob's head and goes where its animal goes. Where a tag is now is
  worked out from the ledger, like head counts, so it cannot drift from the
  history. An intake only adds tags, typed, pasted as a list, or sent by a
  reader that acts as a keyboard. A move, age or end instead lists the mob's
  tags to choose from, with Select all, and a scan or the last few digits of a
  number selects its tag; the list is hidden when the mob has none. Moving a
  whole mob takes its tags with it. When some but not all of a mob's tagged
  animals must be moving, the form asks which before it will record.
- **Tag events.** Animals already standing in a paddock can be tagged from their
  mob on the paddock page. A tag can be replaced (lost, damaged, or recorded in
  error) or cancelled from its own page. None of these changes a head count, and
  each is kept in the ledger like any movement.
- **Licences on the About page.** A *Licences* entry lists the licences of the
  bundled Roboto font, the animal icons and the packages the app uses.
- **Tags screen.** Every tag recorded, searchable by number, with those still on
  the property first. Each tag has its own page and address, showing where it
  is now and everything that has happened to it. Wide windows show the list
  beside the tag.
- Paddock pages say how many of each mob are tagged and list the tags standing
  there.
- **Shareable URLs on the web.** Each property and paddock has its own address
  (`/properties/<id>/paddocks/<id>`), so the browser's back button steps back
  through the tiers, refreshing keeps your place, and a link opens straight to
  a paddock. Hosting now needs unknown paths rewritten to `index.html`; see the
  README. The web build now carries that rule for Vercel (`vercel.json`), so a
  refresh on a deep link there no longer returns 404.
- **Activity links to paddocks.** Each paddock named in an Activity entry
  opens that paddock, including from a paddock's own recent activity, where a
  move links to the other end. Removed paddocks are named but not linked.

- **Developer screen, in debug builds only.** A fifth destination that never
  reaches a release or profile build, with four tabs: **Platform** (the former
  platform-proof screen), **Data** (seed a sample farm, wipe the database,
  check the ledger for negative balances, browse raw table rows including
  soft-deleted ones), **Display** (layout-bounds, repaint-rainbow, performance
  and semantics overlays; theme, text-scale and simulated window-width
  overrides) and **Log** (recent errors, uncaught exceptions and `debugPrint`
  output with stack traces, copyable).
- About shows the platform, version, build number and build mode, so any build
  remains identifiable from a screenshot.
- **Local persistence on all six targets**, via `drift`. The database is real
  SQLite everywhere: a native library on desktop and mobile, WebAssembly in the
  browser. Data survives restarts; nothing is in memory only. This closes the
  question the 0.1.0 notes left open, where storage was called out as the most
  likely thing to invalidate the architecture.
- **Properties and paddocks**, created in-app and persisted, browsed through
  three tiers that each drill into the next: the property list, the paddocks
  under one property, then one paddock's livestock and its own movement
  history. Any number of properties can be added, each with an optional PIC.
  Head counts at every tier are derived live from the ledger, and an empty
  paddock reads as empty rather than as zero.
- **A movement ledger** — the core of the domain. One append-only table records
  all four kinds of event: intake, a move between paddocks, ageing into the next
  class, and an end state such as meatworks or sold. Paddock counts are derived
  from it rather than stored, so history is never lost and cannot disagree with
  the totals. A movement that would drive a count negative is rejected.
- **Movement form**, one sheet serving all four kinds, which offers only
  livestock actually standing in the chosen paddock and preselects the
  destination class from the template's ageing chain. Opened from a paddock, it
  starts with that paddock as the origin.
- **Activity screen**, listing every recorded movement newest first. It is the
  ledger rendered, so it required no separate audit log.
- **Templates screen**, read-only, listing livestock classes and their ageing
  chains. Two provisional templates — Beef and Dairy — are seeded on first run
  from `assets/templates/default_templates.json`; the real lists are still
  awaited, and replacing them is a content change rather than a code one.
- **Storage card on the platform-proof screen**, reporting the database engine,
  SQLite version, location and movement count — so the evidence screenshots now
  prove persistence per platform, not just that the app runs.
- Installation instructions in the README, covering a clone-to-running path:
  installing the pinned Flutter 3.44.9, fetching packages, and the host
  toolchain for each of the six targets. Previously the README documented build
  dependencies but assumed a working Flutter install.
- "Going to production" section in the README, mapping each of the six targets
  to its distribution channel, prerequisites and blockers — signing and
  notarization, store accounts, packaging, and what CI would need to become a
  release pipeline. Documents the gap rather than closing it: nothing about
  deployment is configured.
- **Web loading screen.** The web app shows its name and a spinner, in the
  app's colours and the system's light or dark, while it loads, rather than a
  blank white page until it is ready.

### Changed

- **Every button, chip, segment, list row, card, link and tab that can
  be chosen shows a ring while it has the focus**, the phone's navigation bar
  included, and the export's date fields show it as a
  text field does, so Tab can be followed through the app:
  Material's own highlight was a faint wash that was hard to find, above
  all over the map.
- **Areas group their thousands**, as `369,900.3 ha`, wherever they are
  shown, and an area can be typed the same way. So does every head count
  on the map: its legend, labels, details and hover card, and the place
  finder.
- **On a phone, Tags is under More**, where Map has taken its place in the
  bar.
- **Home's "Last 30 days" follows the setting**, and is titled for it, as
  *Last 6 weeks* or *All time*.
- **A paddock's Deaths lists only those within the setting**, still at most
  ten, and says so when there are none, as *No deaths recorded here in the
  last 30 days*.
- **The Tags list leaves out tags whose animal left before the setting's
  start**, and says how many and that a search finds them. A search still
  looks through every tag. Cancelled and replaced tags stay listed. On a
  device upgraded to this version these take effect at the 30-day default;
  choosing Always in Settings shows everything as before.
- **Every page's bar is a breadcrumb trail from Home**, each step led by its
  icon, as in *Home › Properties › Riverbend Downs › North Ridge*. Each step
  before the page is a link back to it. Where the trail is short of room, the
  longest steps before the page shorten first, so the page's own name stays
  whole. On a phone the bar shows the page alone, with a back arrow below a
  destination's top. Tags now shows the trail to a tag, where it showed only
  *Tags* on a wide window.

- **The app opens on Home**, not Properties, and so does an address it doesn't
  know. On a phone the bottom bar holds Home, Properties, Activity, Tags and
  More, every label still whole on a 320 dp screen.

- **Built with Flutter 3.47.9**, up from 3.44.9, locally and in CI.

- **A class is named with its template**, as in *Steers (Feeders)*, since
  Feeders and Backgrounders both have steers. Its age band, now optional,
  follows after a dot. Activity also puts the class after a dot rather than in
  brackets, and an end now says which class left.
- **A mob's actions are in a menu.** Mark ready to sell, Record death and Add
  tags sit behind ⋮ on each mob.
- Navigation is now Properties, Activity, Tags, Templates, About.
- **The phone's navigation bar is Properties, Activity, Tags and More.**
  More lists Templates and About, and shows as selected while either is open.
  With every destination in the bar, the labels had too little room and broke
  mid-word ("Properti/es"). Wider windows still list them all in the rail.
- **Action buttons are a circle on a phone, a pill elsewhere.** Record
  movement, Add property and Add paddock show only their icon on a narrow
  window, so they cover less of the page. Hovering one, or holding a finger on
  it, opens it out to show its label. Wider windows keep the label, on a fully
  rounded button.
- **Every column of Properties keeps its own action button.** With properties,
  paddocks and a paddock side by side, Add property, Add paddock and Record
  movement each sit in the bottom-right corner of their own column, rather than
  only the deepest column's button showing in the corner of the page.
- **One look for every form and dialog.** Record movement, Add tags, new
  property and paddock, Replace tag and Cancel tag all rise from the bottom edge
  and come to rest centred, at the same width, with the title above and Cancel
  beside the main button below. Record movement and Add tags gain that Cancel
  button, having lost the drag handle they were closed by. Where a button is
  disabled, a line above it says what is missing. The new property and paddock
  fields are outlined, like every other field.
- **What stops a form sits above its buttons, not on one.** Record movement
  and Add tags used to put the reason in the main button's label, which kept
  changing width. On a phone the longer reasons stacked the button under
  Cancel, and at 320 dp they ran out of the button. The button now keeps its
  own label.
- **Movement kinds are icons.** The four labels no longer fit the form on a
  phone, so Intake, Move, Age and End are icons alone, named on hover or long
  press. Age is now a clock turning forward rather than a cake, in the form
  and in Activity.
- **Activity names tags.** Entries list the tags a movement carried, each
  linking to its page, and tag events read as what happened to the tags.
- **The local database upgrades itself** the first time this version opens it,
  to make room for tags. Existing properties, paddocks and movements carry over
  untouched, in the browser as on every other target.
- Developer → Data seeds a few tagged animals with the sample farm, and Check
  ledger also reports any mob holding more tags than head.
- **Wider sidebar highlights.** When the sidebar shows labels, hovering a
  destination, and the marker on the current one, now covers the label as well
  as the icon, so the whole row is one target.
- **Navigation stays on screen while browsing properties.** Opening a property
  or paddock no longer covers the navigation rail or bottom bar.
- **Wide windows show the tiers side by side.** With room for two panes, the
  parent list stays beside what you opened; with room for three, properties,
  paddocks and one paddock's livestock all show at once. Breadcrumbs in the
  title bar step back up. Narrow windows still show one tier at a time.
- On windows wide enough for the side rail, an app header now runs across the
  top with the app's name, and each page's title bar sits beneath it, beside
  the rail. Phones keep a single bar.

- The Platform destination is gone from navigation. Its screen now lives under
  Developer, so release builds show Properties, Activity, Templates and About.
- The About screen, web manifest and package description no longer carry the
  Skrog name. It remains only where it marks authorship: the `com.skrog`
  application ID, copyright and company fields.
- Navigation now leads with the domain: Properties, Activity, Templates, then
  Platform and About. The platform-proof screen remains, demoted from the
  landing screen but still carrying evidence.
- Display name is **Property Management App** on all six targets, replacing the
  raw Dart package name (`property_management_app`) that every platform except
  iOS was showing in launchers, window titles and browser tabs. Executable and
  bundle filenames on Linux and Windows are unchanged.

### Removed

- **The theme override on the Developer page**, replaced by the one in
  Settings, which is kept between launches.

- **The provisional Beef and Dairy templates.** Nobody uses the app yet, so
  the first launch of this version replaces them rather than carrying them
  over. Every movement names a class, so the movements and tags recorded
  against them go too. Properties and paddocks stay.

### Fixed

- **A tag typed without Enter is recorded with the rest.** Add tags and the
  movement form held back a typed tag until Enter added it, showing *Finish
  the typed tag* in red, even for an Other ID, which any number is. A whole
  number now counts as typed and is recorded with the form. Only a part of
  an NLIS number still holds the form back, and no longer in red.
- **The tag field reads as one to type in.** Its label sits on the border,
  so *Type or scan a number* shows inside it beside the tag type, with *For
  several, press Enter after each* beneath. It looked like the tag type's
  menu, and a tag number went into the note instead. Add tags now opens
  with the cursor in it, and says *Tag numbers go in Tags, not the note*
  when only the note is filled in.
- **Tab goes round the window a part at a time**: the rail, the page's bar,
  then the page, or on a phone the bar, the page and the bottom bar. It
  took the page by where things sat on screen, so on Home it went back and
  forth across the columns, on Properties between the panes, and in
  Settings it lost its place once the page had scrolled. It now finishes
  each column or pane before the next.
- **Tab brings what it reaches into view** when it comes round to the top of
  a page scrolled down, which was left out of sight.
- **The map on Home is one stop for Tab**, not two.
- **In a browser, Up and Down go through a menu**, a dropdown's list and a
  sheet. They did nothing there, however the menu was opened: a browser
  has them scroll the page.
- **A search list's arrow says what it does**, *Show choices* or *Hide
  choices*, to a screen reader and on hover, and keeps the focus when a
  choice puts *Clear* beside it.
- **On a phone, the round action button shows its label while it has the
  focus**, as it does while hovered or held.
- **An intake from a paddock goes into it.** *Record movement* from a
  paddock left *Into* empty once the form was switched to an intake, or
  opened on one as the default kind, though it had the paddock in hand.
- **In a browser, movements are no longer lost when the tab closes.** A
  movement, tag event, drawn boundary or template edit could stay unsaved
  until something else was saved after it, and was gone if the tab was
  closed or reloaded first. drift is upgraded to 2.36.0, which saves each
  as it is made. Phones and desktops were never affected.
- **Tab goes through the map's controls before the panel beside it.** On a
  wide window, Tab went back and forth between the two, a control then a
  panel button, row by row.
- **The rail scrolls on a short window**, such as a phone on its side, where
  its destinations overflowed the bottom.
- **Activity reaches every movement.** It listed only the latest 200, with
  no way further back. *Show older movements* at the foot of the list now
  adds 200 more at a time.
- **A paddock's Deaths and Recently left show more on asking.** Each stopped
  at ten, even with ended stock kept always. *Show more* now adds ten at a
  time.
- **Dates are typed day first.** Typing a date into the death form's
  calendar expected month first, the US order, unlike every date the app
  shows. The app now uses Australian English throughout, so the calendar
  takes dd/mm/yyyy.
- **Breadcrumbs no longer jump as they become links.** Opening a property or
  paddock turned the crumb before it into a link and nudged its text sideways;
  every crumb now keeps its place.
- **Linux shows the same font on every machine.** The app now carries Roboto,
  the font Material asks for on Linux, instead of falling back to whatever the
  distro has installed (Ubuntu, Cantarell, DejaVu Sans…). Android and web were
  already in Roboto and look the same; web no longer fetches it from Google
  Fonts. Windows and Apple platforms keep their system fonts.
- **The movement form no longer calls a full list empty.** Before anything was
  chosen, *Mob* read "This paddock is empty" and *To paddock* "No paddocks yet",
  whatever the paddock held. They now read "Choose…", and say a list is empty
  only when it is.
- **A property's action button is *Add paddock*, however many it has.** Once a
  property had one paddock, the button became *Record movement* and adding
  another fell to a bare `+` in the far corner of the app bar, easy to miss.
  *Record movement* now belongs to an open paddock, and the `+` is gone.
- Application ID is now `com.skrog.propertyManagementApp` on all six targets.
  Android was scaffolded as `com.skrog.property_management_app` and Linux
  likewise, so the identity claimed in 0.1.0 held only on Apple platforms.
  Corrected while nothing is published — on Android and Apple platforms this
  identifier is permanent from first release. The Android Kotlin `namespace` is
  deliberately left as-is, being the source package rather than the app ID.

## [0.1.0] - 2026-08-09

Initial six-platform pilot. Establishes that a single Flutter codebase builds
and runs on every target Skrog needs, ahead of designing livestock transfer
tracking on top of it.

### Added

- Flutter 3.44.9 project scaffolded for all six targets — web, Android, iOS,
  Linux, macOS and Windows — under the `com.skrog.propertyManagementApp`
  bundle ID.
- Platform-proof screen reporting each target's own OS, device, runtime, build
  mode and live display metrics, so a screenshot per platform serves as evidence.
- Adaptive shell driven by Material 3 window size classes: bottom navigation bar
  under 600 dp, collapsed rail to 840 dp, extended rail beyond. Layout keys off
  window width only, never the operating system.
- Input-modality probes for mouse hover, `Ctrl`/`Cmd+R` keyboard refresh and
  pull-to-refresh, covering desktop and touch alike.
- Placeholder paddocks screen with static data, and an about screen listing the
  six targets and marking the current one.
- `device_info_plus` and `package_info_plus`, both verified as supporting all
  six platforms.
- Test suite covering breakpoint boundaries, navigation switching across size
  classes and page rendering, without requiring platform-channel mocks.
- GitHub Actions matrix building all six targets on `ubuntu`, `windows` and
  `macos` runners, gated behind analyze and uploading every artifact. iOS builds
  with `--no-codesign`, so no Apple Developer account is required.

### Notes

Platform fact gathering deliberately avoids `dart:io`, whose absence breaks the
web build at compile time rather than at runtime, and tests `kIsWeb` before
`defaultTargetPlatform` because the latter reports the host OS in a browser.

Offline-first storage, camera and QR tag scanning, and GPS remain unproven and
out of scope.

<!-- No release tags exist yet, so these point at commits. Once v0.1.0 is
     tagged, switch them to the conventional compare/tag URLs. -->

[unreleased]: https://github.com/skrog56/property-management-app/compare/bd9a8fb...HEAD
[0.1.0]: https://github.com/skrog56/property-management-app/commit/bd9a8fb
