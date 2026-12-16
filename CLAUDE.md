# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A Flutter app for livestock transfers, reaching **web, Android, iOS,
Linux, macOS and Windows** from one codebase.

It began as a platform-reach pilot — a shell with no persistence and no domain
logic — and that question is now settled and demonstrated. The app has since
grown a real local domain: properties, paddocks, livestock templates, and a
movement ledger stored in SQLite on all six targets. Livestock is counted by
class, with optional tag numbers (mostly NLIS) for the animals someone wants to
follow individually.

It is still early. There is **no backend**: no accounts, no roles, no sync, no
admin approvals. Everything is single-user and local to the device. That is a
deliberate staging decision, not an oversight — see `JOURNAL.md`.

## Commands

```bash
flutter analyze                              # must be clean
flutter test                                 # full suite
flutter test test/ledger_test.dart           # one file
flutter test --plain-name "extends the rail" # one test by name
flutter pub get

dart run build_runner build                  # after editing lib/data/tables.dart
```

Run and build (see README for host-OS requirements per target):

```bash
flutter run   -d chrome | linux | windows | macos | <device-id>
flutter build web | linux | apk | windows | macos --release
flutter build ios --release --no-codesign    # iOS without an Apple account
flutter devices
```

## Repo rules

**Work goes on `dev`; `main` is what is deployed.** Commit and push to `dev`.
`main` moves only by merging `dev` into it, which deploys the web build, so
never commit or push to `main` directly unless asked to release.

**Update `CHANGELOG.md` in the same commit as any user-visible change.** Add an
entry under `## [Unreleased]` using Keep a Changelog headings (Added, Changed,
Fixed, Removed). Do not create a new version heading unless explicitly asked to
cut a release — bumping `version:` in `pubspec.yaml` is a deliberate act, not a
side effect. Internal refactors that change nothing observable need no entry.

**Append to `JOURNAL.md` at the end of a substantive work session.** Newest
entry first, `## YYYY-MM-DD — short title`. Record what was done, what was
decided and why, and what remains open. It is a narrative record for humans, not
a duplicate of the changelog: the changelog says *what changed*, the journal says
*what happened and why*.

**Keep inline commentary sparse.** Comment what the code cannot say for itself —
a constraint, a rejected alternative, why a line exists at all. Reasoning that
justifies a design belongs in `JOURNAL.md`, not in a header comment.

## Architecture

```
lib/
  app/         MaterialApp, seeded M3 theme, go_router routes and shell
  shell/       AdaptiveScaffold, WindowSizeClass breakpoints, TierPage —
               the route every drill-down tier is built as — FormDialog,
               which every form and confirmation is built as and opened by
               showFormDialog, CardGrid, rows of cards as tall as the
               tallest in each, PillToolbar, a PillSearchField and the
               PillChips beside it at one height and outline, stacked when
               the search's hint wouldn't fit, SearchPicker, a field
               that narrows a long list as you type, and can leave it
               unchosen with one tap where nothing is a choice too, and TrailBar, every
               page's bar: the Crumbs from Home to the page, each led by
               its icon, or on a phone the page alone, and its BarActions,
               labelled, or on a phone icons alone, and mayLeave, asked
               before its crumbs or back arrow leave unsaved work; KeptTab, a tab that
               keeps its state while another is shown; figure, a count
               with its thousands grouped; focusRing, the ring
               the theme gives every button while it is focused, and
               Ringed, the same around a list row, card or link, which no
               theme reaches, and OwnFocus, whether the focus is a row's
               own rather than a button's within it; FocusRegion, the
               order Tab takes the rail, bar, page and bottom bar in, the
               page as it is built (TreeOrderTraversalPolicy), and
               RevealingTraversal, which scrolls the stop Tab reaches into
               view either way, firstStopIn, where Skip to content
               lands, and appActions, the app's actions, which
               let Up and Down move through a menu in a browser, where
               Flutter has them scroll; FullScreen, which a
               page offers and the shell honours while it is shown, putting
               the navigation away and, through a conditional import
               (`full_screen/system.dart`), the browser's or phone's bars
  data/        Drift schema, repository, platform-specific connection
  features/
    home/             Where the app opens: the head on hand, headline
                      figures and a section for each page, each leading to it
    properties/       Three tiers: properties → paddocks → one paddock's livestock,
                      laid out as list-detail panes by PropertiesBrowser;
                      MobMenu, what a mob offers, there and on the map
    map/              Every drawn property and paddock over satellite or
                      streets tiles (MapBase, the one place they're defined),
                      chosen by tap (property first, then the paddock in
                      it; a double tap goes to what the first chose), or
                      by Space at AimLayer's crosshair the same way, and
                      held by the page, not the URL or the trail: `?property=` / `?paddock=`, with
                      `&draw=1` to draw its boundary or `&draw=new` a new
                      paddock in it, only carry a link in from another
                      page, and are dropped from the URL once followed;
                      Add, a menu of New property, New paddock and
                      Import, the property drawn, then named
                      (DrawBanner and a frame mark drawing,
                      and BoundaryDraft holds the corners and their
                      undo, what they must lie within, take in or keep
                      clear of, and its guides, which `snapToGuides`
                      puts a corner onto, by a tap or at AimLayer's
                      crosshair by a key); Measure, a BoundaryDraft
                      that is never saved, in MeasurePanel;
                      CameraGlide, which every move the app makes
                      goes through rather than `fitCamera` or `move`,
                      so the camera glides, or cuts when motion is
                      reduced; HoverCard, in a `_Pin` to the label of
                      what a click would choose, laid out in the map
                      so it moves with the camera; PlaceFinder, the
                      farm's own places,
                      all of them once focused, narrowed as typed, and a
                      search by name through
                      Nominatim, whose policy it keeps (on submit only,
                      one request a second, results kept); on a wide
                      window the details or drawing panel beside the
                      map, which `map.panel` keeps put away, or on a narrow
                      window in a
                      DraggableScrollableSheet, with the credit and scale
                      kept clear of it; ColourBy and Shading, what fills
                      the paddocks and the MapLegend that says so;
                      MapServices, all it reaches
                      outside the app for, which tests replace
                      (`MapServices.offline`, or with fakes); Locator,
                      My location through geolocator; ImportDialog, shapes
                      from GeoJSON, KML or KMZ (`readBoundaries`, told
                      apart by content) to where each is chosen to go
    transfers/        The movement form — one dialog, four kinds — which a
                      mob's Record death and ready-to-sell shortcuts open
                      locked to one job
    tags/             Tag list and pages (list-detail panes by TagsBrowser),
                      TagField (new tags) and TagPicker (a mob's tags), the
                      add-tags dialog
    activity/         The ledger, rendered a page at a time, whole or
                      narrowed to one paddock (`?paddock=` on its URL)
    templates/        The template editor: templates and the animal each
                      counts, their classes, and each class's ready-to-sell
                      twin, searched, grouped, sorted and dragged into
                      order on one page;
                      SpeciesIcon, each animal's icon; ClassLine, a class
                      led by it, and classEntry, the same to choose in a
                      SearchPicker
    settings/         Two tabs, kept in the URL (`?tab=data`). Settings:
                      how long ended stock stays visible, the default
                      movement type, property and end destination, whether
                      tags are used and the default tag type, the area
                      unit, the Templates view and the theme. Data: the
                      export, which the bar on Home and Activity links to
    export/           ExportPanel, the Data tab: the lists
                      (ExportData, read from what the app already
                      derives), their four formats, and saving through
                      file_picker, which tests replace with an ExportSaver
    developer/        Debug-only tools; hosts platform_proof as a tab
    platform_proof/   The evidence screen and fact gathering
    about/            Target checklist and build identity
```

Developer tooling is reachable **only** through the const `devMode`
(`lib/features/developer/dev_mode.dart`, i.e. `kDebugMode`), so release and
profile builds tree-shake it out. Don't import `features/developer/` from
anywhere that isn't itself behind that gate, beyond `app/router.dart` and
`main.dart`.

Three invariants carry the project. Each is easy to break without noticing, and
breaking any of them costs either a platform or the data model.

### 1. Layout keys off window width, never the operating system

`WindowSizeClass.fromWidth` (`lib/shell/breakpoints.dart`) drives every layout
decision — navigation affordance, column count. A phone in landscape, a tablet,
a resized desktop window and a narrow browser tab must all get the same
treatment, and they only do if width is the sole input.

Never branch layout on `defaultTargetPlatform`. If you find yourself wanting to,
the breakpoint model is the thing to extend.

**Every page's bar is a `TrailBar`.** The router builds it for a flat
destination from the destination's rail icon and label, and the Properties
and Tags browsers extend the same trail with their tiers. Don't give a page a
bare `AppBar` title, or its trail stops matching the rest. The map is the
one page with no bar, for the room: its actions are among its controls.

The same goes for drill-downs: how many tiers sit side by side is
`WindowSizeClass.panes`, measured on the content area beside the rail, not the
whole window. Every tier is a route (`lib/app/router.dart`), so the narrow
layout gets a back stack and the browser gets URLs from the same definition.

### 2. `dart:io` only behind a conditional import

`dart:io` does not exist in a browser, and its absence fails the **web build at
compile time** — a runtime `if (!kIsWeb)` guard does not help, because the build
never gets that far. This is the most common way a Flutter app quietly stops
being cross-platform.

It may therefore appear **only** inside a conditional-import branch the web
build cannot reach, never in shared code. `lib/data/connection/` is the pattern
to copy:

```dart
export 'connection_unsupported.dart'
    if (dart.library.io)         'connection_native.dart'
    if (dart.library.js_interop) 'connection_web.dart';
```

`path_provider` is subject to the same rule — its API returns `dart:io`
`Directory` objects, so importing it in shared code breaks the web build just as
surely.

Prefer `defaultTargetPlatform` for identity and `device_info_plus` for detail,
as `lib/features/platform_proof/platform_facts.dart` does. Tests are exempt:
they only ever run on the Dart VM, so `drift/native.dart` is fine there.

Related trap, encoded in that same file: **test `kIsWeb` before
`defaultTargetPlatform`.** In a browser `defaultTargetPlatform` reports the
*host* OS — `TargetPlatform.linux` for Chrome on Linux — and there is no
`TargetPlatform.web` value. Switching on it alone misidentifies every web
session.

**`flutter build web` is the gate.** Run it before believing any change to
`lib/data/` is safe; it is the only check that catches a `dart:io` leak.

### 3. Head counts are derived, never stored

`movements` is an append-only ledger. A paddock's count is a fold over it:

```
head(paddock, class) = Σ(movements in) − Σ(movements out)
```

All six movement kinds — intake, move, age, end state, tag and ready to sell —
are the same row shape, which is why one Activity view serves all of them, and
one form all but tag events. Ageing is a movement whose paddock does not change
and whose class does; a move is the reverse. Ready to sell is a class change
too, between a class and its ready-to-sell twin, either way. A tag event changes
neither: its from and to are the same mob, so it nets to zero, and it exists to
carry its `movement_tags`.

Tags follow the same rule. A tagged animal is one of its mob's head, and a tag
is wherever its latest `movement_tags` link left it — derived by
`_tagLatest` in the repository, never stored. That makes tag positions depend on
order, as head counts do not, so `record` refuses to date a movement before a
tag's latest one.

Never add a `head` column to `paddocks`, never store where a tag is, and never
update a movement in place. The ledger is what makes the eventual offline sync
tractable: append-only logs merge without conflict, and the only genuine
conflicts — a count driven negative, or a tag in two places, or a mob left with
more tags than head, by two offline edits — are the checks in
`LivestockRepository.record` and the tag events beside it. All of them throw a
`LedgerConflict`.

For the same reason, rows use **client-generated UUIDs** and **soft deletes**.
Neither can be retrofitted once devices are syncing.

## Forms

Every form and confirmation is a `FormDialog`. While something stops it being
submitted, pass the reason as `blocker`. It shows above the buttons and
disables the action, which keeps its own label. Don't put the reason in
`actionLabel`: the label's width then changes as the form fills in, and the
buttons stack on a phone.

**A field whose value is wrong is shown in red**, the error colour standing in
for the focus colour. Pass `wrongField` as its `InputDecoration.error` when the
blocker is about that field: over a limit, clashing with another field, already
recorded elsewhere. If two fields clash, mark both. A field that is only
*empty* is not wrong and stays as it is, or a new form would open in red. A
field's own validation message still goes in `errorText`.

**A choice from a list that grows is a `SearchPicker`**: properties, paddocks,
mobs and classes, which a station adds to without limit. A short fixed list,
such as end states or tag reasons, stays a `DropdownButtonFormField`, where
typing would only slow the choice. A class or mob is a `classEntry`, so it is
led and found by its animal.

## Map

**Both tile sources are keyless and defined only in `MapBase`**
(`lib/features/map/map_tiles.dart`): Esri World Imagery and OpenStreetMap.
Esri's terms want an account once the app has real users, so the satellite
source must move to a keyed plan before then. OpenStreetMap blocks a native app
that doesn't name itself (`userAgentPackageName`) and wants its credit shown for
at least five seconds, which `MapCredit` does: keep it. It stands in for
flutter_map's `ExpandableAttributionLayer`, whose button and link the keys
can't reach.

**Nominatim allows one request a second, never one per keystroke**, and wants
results kept. `NominatimSearch` keeps to all three. Don't make the place search
narrow as it is typed.

**Everything the map reaches outside the app for goes through `MapServices`**:
tiles, the place search, the location, the file chooser. Tests pass
`MapServices.offline` or fakes, so none touches the network or a plugin
channel. Something new the map reaches for belongs there too.

**Tiles are fetched through `TileClient`**, which answers a request the
server can't be reached for as 304 Not Modified. That is what has flutter_map
draw a kept tile however stale, so pass it to every `TileLayer` (through
`MapBase.layers`). flutter_map keeps viewed tiles in the OS cache directory,
deliberately: a tile cache in application support would go into the phone's
backups, and Android skips an app's backup altogether past 25 MB.
`test/tile_client_test.dart` runs flutter_map's own tile loader against a
stale tile, so an upgrade that changes how it handles a 304 fails there.

**Amber is what is chosen, and nothing else on the map.** Every scale in
`Shading` is one blue, and its animals are blue, red and aqua, each checked
for colour blindness against both bases. A fourth animal can't be told
apart by everyone, so the rest are *Mixed or other*. When a paddock was
last grazed is `PaddockSummary.lastGrazed`, folded from the ledger like a
head count.

**The map's keys belong to `_mapKeys`**, the node flutter_map is given as its
own, with its arrow panning off: the page steps the camera itself. They are
handled only while that node has the primary focus, so a field over the map
still gets what is typed into it. The crosshair and focus ring show only while
`KeyboardInUse`, so a mouse or touch sees neither. Anything labelled inside the
map is a `Semantics(container: true)`: the map's focused node otherwise takes
its label, and `find.bySemanticsLabel` then finds the whole map.

**Location is asked for while the app is open, never in the background**, and
each platform needs its own leave: both location permissions in the Android
main manifest, `NSLocationWhenInUseUsageDescription` on iOS,
`NSLocationUsageDescription` and the `personal-information.location`
entitlement on macOS. Missing any, that platform refuses without saying why.

## Data layer

`lib/data/tables.dart` is the schema; `app_database.g.dart` is generated, so run
`dart run build_runner build` after touching it. `build.yaml` stores timestamps
as ISO-8601 text rather than drift's default unix seconds — the ledger orders by
time and whole seconds are not precise enough.

**Every schema change is a migration.** Databases already exist in the field —
the web build on Vercel among them — so bump `schemaVersion` and run
`dart run drift_dev make-migrations`. It snapshots each version under
`drift_schemas/`, regenerates the `stepByStep` helper in
`lib/data/app_database.steps.dart` and the schema files under `test/drift/`. The
snapshot of the version being left must exist before `tables.dart` changes, so
if it is missing, run the command once first. Write the step in
`AppDatabase.migration` (`createTable` leaves out indexes; create those too),
then add a data-integrity test for it to
`test/drift/app_database/migration_test.dart`, which the command generates only
once.

Nobody uses the app yet, so a step may replace data rather than carry it over,
as v3 did with the provisional templates. Say plainly what it discards. That
stops once the app has real users.

**Settings live in the `settings` table**, one row each, its id the setting's
name rather than a UUID, so two devices that set the same one meet in one row.
`AppSettings` (`lib/data/app_settings.dart`) reads them once at launch, keeps
them in memory and writes each change through. It hangs off the repository as
`repository.settings`, a `ChangeNotifier`, so a page with the repository has
them and listens for changes. A feature keeps its own with `settings['name']`
and `put`. The developer reset leaves them alone.

**An area is stored in hectares** whatever `AreaUnit` the user chose. Show it
with `settings.areaUnit.format`, and convert what is typed with `toHectares`.

**A boundary is one outer ring in WGS 84**, no holes and no parts, stored as a
GeoJSON Polygon geometry in the `boundary` column of `paddocks` and
`properties`. Read and write it only through `Boundary`
(`lib/data/boundary.dart`), which closes the ring counter-clockwise and
measures it on a sphere. Saving a paddock's boundary sets its `hectares`; a
property has no area column, so its area is always its boundary's.

**A drawn paddock lies within its drawn property.** Every way a boundary is
saved (drawing a paddock, drawing a property, importing) checks it with
`liesWithin` and offers `takingIn`, the property widened, before writing
(`lib/data/boundary_fit.dart`). Both treat a corner within 5 cm of an edge as
on it, so a corner snapped there still fits once both are rounded to seven
places. Write the paddock and the widened property together, through
`setBoundaries`. Boundaries saved before the rule may break it; nothing
checks them until they are redrawn.

**A drawn paddock doesn't overlap its neighbours.** Drawing one, new or
redrawn, checks it with `partsInside` against the property's other drawn
paddocks and offers `trimmedBy`, cut back to their edges, before the
property check, with the same 5 cm. Importing checks the same, each
paddock in the file against those drawn that stay and those before it.

**A drawn property doesn't overlap other properties.** Drawing one, new
or redrawn, and importing its boundary trim it the same way, before its
paddocks are checked, and widening a property to take in a paddock is
refused where it would overlap another (`overlapped`).

**Tags turned off hide only the ways in**: the Tags destination, Home's tile,
an intake's tag field and a mob's *Add tags*. Anything that shows tags already
recorded, or asks for a mob's tags when its tagged head moves, stays, or the
ledger would refuse the movement.

**How long ended stock stays visible is a `Retention`**, and a page reads its
cutoff from `retention.since(now)`, null for always. It hides old end states
from view, never from the ledger: Activity always shows everything.

**A class is never shown without its template.** The same kind can sit in two
(Backgrounders and Feeders both have Steers), so `StockClass.label` names a
class everywhere, as `Steers (Feeders)`. Don't format one by hand. A watch that
shows labels must also read `livestock_classes` and `templates`, or an edit in
the template editor won't reach a page already open.

**Web needs two files in `web/`**: `sqlite3.wasm` and `drift_worker.js`, taken
from the [drift release](https://github.com/simolus3/drift/releases) matching
the pinned version. Without them the web build compiles and then fails at
runtime. Re-download both when upgrading drift.

Native builds keep the database in the **application support** directory, not
drift's default of documents — documents is user-visible and often cloud-synced,
and a sync client copying a live SQLite file can corrupt it.

### Dependencies

`device_info_plus`, `package_info_plus`, `drift` + `drift_flutter`,
`path_provider`, `uuid`, `go_router`, `file_picker`, `pdf`, `archive`,
`flutter_map` + `latlong2`, `url_launcher`, `http`, `geolocator`, `xml`,
`polybool`, and `flutter_localizations` from the SDK, which sets the app in
Australian English (`lib/app/locale.dart`) so Flutter's own widgets read and
write dates dd/mm/yyyy, as the app does. A test
that opens a date picker needs the same locale, which `pumpPage` and
`pumpRouted` pass. Before adding any dependency, verify on pub.dev that it
supports all six targets — a plugin that misses one silently removes a target
from the matrix.

Three obvious choices are already rejected on exactly those grounds, so do not
reach for them without reopening the decision:

- **`cloud_firestore`** does not support Linux.
- **`google_maps_flutter`** does not support Linux, macOS or Windows. Use
  `flutter_map`, which is pure Dart, as the map does.
- **`share_plus`** cannot share files on Linux. Export saves through
  `file_picker` instead, which needs the macOS
  `files.user-selected.read-write` entitlement.

**`excel`** is rejected too, for another reason: it has not been published
since 2024 and needs an `xml` older than `pdf` accepts. The workbook is
written by hand in `export_formats.dart` and zipped with `archive`.

**`drift` must stay at `^2.36.0` or later**, with its `web/` files from the
same release. 2.35.0 left a transaction's writes unsaved in the browser
until a later write outside one, so a movement was lost if the tab closed
first; 2.35.1 fixed it.

**`geolocator` must stay at `^14.1.2`.** Linux arrived in 14.0.2, through
GeoClue, which holds `dbus` at 0.7. Left to choose, pub took 14.0.1 to keep
a newer `dbus`, and the lock showed no Linux package at all: check for
`geolocator_linux` in `pubspec.lock` after any upgrade.

**`polybool`** is pure Dart but hasn't been published since 2023, and its
tolerance is a fixed 1e-10 in whatever units it is given. `boundary_fit.dart`
feeds it a plane scaled so that is 5 cm; keep every use of it there. If it
ever stops building, that file is the only one to replace.

Animal icons are not a dependency either. Material Icons has no cattle, sheep
or goats, so `SpeciesIcon` paints IconOven's MIT-licensed stroke icons from
their SVG path data, and `main.dart` registers the licence. A new animal needs
only its path data pasted in.

## Tests

Tests avoid platform-channel mocking entirely by testing widgets directly rather
than booting the full app, and by running the database in memory via
`AppDatabase(NativeDatabase.memory())`.

Shared helpers live in `test/support.dart`. Two gotchas are encoded there:

- **Never `pumpAndSettle` a page that shows a `CircularProgressIndicator`** — a
  running animation means the tree never goes idle and the test hangs. Use
  `drain(tester)`, which pumps a bounded number of frames.
- **Use `testPage` rather than `testWidgets` for any page holding a drift
  stream.** Disposing a drift `StreamBuilder` schedules a zero-duration timer,
  and `testWidgets` fails a body that ends with one pending. `testPage` unmounts
  the tree and pumps once more, inside the body, to drain it.

Window size is set through `tester.view.physicalSize` with
`addTearDown(tester.view.reset)`, which `pumpPage` handles. It also mounts
`RepositoryScope` **above** `MaterialApp`, as `app.dart` does — a scope inside
the home page is invisible to routes pushed by a drill-down, which build from
the navigator.

Anything that navigates uses `pumpRouted`, which mounts the real routes at a
given location. After navigating, use `settle(tester)` rather than `drain`: a
page transition outlasts `drain`, and the page beneath stays onstage until it
ends.

Widget tests draw text in a test font whose every glyph is a full square, so a
test can't tell whether text fits. Asserting no layout exception is not enough.
To check fit, load the real font, as `test/bottom_bar_labels_test.dart` loads
the bundled Roboto from `assets/fonts/`, and keep that test in its own file: a
loaded font lasts for the file's isolate.

Roboto is bundled under its own family name and deliberately **not** set in the
theme. Linux, Android and web ask for Roboto by default and get the bundled
copy; Windows and Apple platforms ask for their system fonts and keep them.
Setting `fontFamily` in `buildTheme` would override those too.

Widget tests run as Android with a touch pointer, which is the one case
where a press outside a text field leaves its focus alone. In a browser,
and on the desktop with a mouse, the press takes the focus before the click
lands, so anything shown only while a field has the focus is gone by then.
Test such a click with `kind: PointerDeviceKind.mouse` and a frame pumped
between down and up (`startGesture`, `pump`, `up`), since `tester.tap`
draws none. Whatever floats beside a field and is clicked belongs in a
`TextFieldTapRegion`, as `PlaceFinder`'s results are.

Text with inline links is `Text.rich` with `WidgetSpan`s, which
`find.textContaining` reads as a placeholder. Use `findRichText`, which puts
the link text back.

If you add a test that boots `PropertyManagementApp`, it will need
`device_info_plus` and `package_info_plus` channel mocks — prefer testing the
widget under it instead.

## Toolchain

Flutter **3.47.9** stable, pinned in `.github/workflows/ci.yml`. Keep the
workflow's `FLUTTER_VERSION` in step with any local upgrade.

Flutter compiles natively, so **each target must be built on its own OS**. There
is no cross-compiling to Windows from Linux, or to Apple platforms from anything
but a Mac — the CI matrix exists to cover the hosts a given developer lacks.
`flutter create` does generate `ios/`, `macos/` and `windows/` scaffolding from
templates on any host, so those directories are committed and buildable
elsewhere without a Mac or PC present.

Android needs JDK 17 (Gradle rejects 8). Flutter is pinned via
`flutter config --jdk-dir`, independent of the system `java` alternative.

## CI

`.github/workflows/ci.yml` builds all six targets and uploads each artifact,
on a push to `main` and on pull requests; a push to `dev` runs only `analyze`
and the tests. Every build is gated behind a passing `analyze` job, and
superseded runs are cancelled — both to limit runner spend, since macOS bills
at 10x and Windows at 2x on private repositories.
