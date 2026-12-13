# Property Management App

A Flutter app for livestock transfers, running from **one codebase on all six
platforms**: web, Android, iOS, Linux, macOS and Windows.

It began as a pilot answering one question — "can we actually ship this
everywhere?" — with evidence rather than a vendor claim. That question is
settled, and the app now has a real local domain: properties, paddocks,
livestock templates and a movement ledger, stored in SQLite on every target.

There is **no backend yet**. No accounts, no roles, no sync, no admin approvals
— everything is single-user and local to the device. That is a staging decision
rather than an oversight; see [`JOURNAL.md`](JOURNAL.md).

## What it does

- **Home** — where the app opens: the head on hand, headline figures, what is
  ready to sell, each property, the head in each class, the last 30 days'
  comings and goings and the latest movements, each leading to its own page.
- **Properties** — three tiers, each drilling into the next: properties, the
  paddocks under one property, then the livestock standing in one paddock with
  that paddock's own movement history. Head counts at every tier are derived
  from the ledger.
- **Map** — every property and paddock drawn on satellite imagery or a street
  map, each showing its head; pointing at one shows its mobs, and a tap its
  details and a link to its page. Boundaries are drawn corner by corner on
  the map or imported from GeoJSON, KML or KMZ, and a paddock's area comes
  from its boundary. A paddock stays within its property, whose edge its
  corners snap to, or the property is widened to take it in. The map finds a town or road by name and shows where
  the device is.
- **Movements** — one form records all four kinds of event: intake, a move
  between paddocks, ageing into the next class, and an end state such as
  meatworks or sold. Counts are **derived** from an append-only ledger rather
  than stored, so history is never lost and totals cannot disagree with it. A
  movement that would drive a count negative is refused.
- **Tags**, optional — any movement can name the tag numbers of the animals in
  it: NLIS (the NLIS ID or the RFID) or any other identifier. Each tag is one of
  its mob's head and goes where its animal goes; where a tag is now is derived
  from the ledger, like the counts. Animals already in a paddock can be tagged,
  and a tag replaced or cancelled, without moving a count. Every tag has its
  own page with its whole history, and the Tags screen searches them by number.
- **Activity** — every movement, newest first, naming the tags it carried. It
  is the ledger rendered, so it needed no separate audit log.
- **Deaths and stock ready to sell** — every mob can record a death, which each
  paddock lists, and Feeders and Fats stock can be marked ready to sell. Both
  are ledger movements like the rest, so what is ready to sell is counted, not
  noted.
- **Templates** — the classes livestock is counted in: Breeder, Backgrounders,
  Feeders and Fats to start with, each class named with its template, as in
  *Steers (Feeders)*. Each template is for one animal, cattle, sheep, goats or
  another, shown by its icon. Templates and classes can be added, edited and
  removed, with optional breeds and age bands, ageing chains, and ready-to-sell
  twins, and both put in an order of their own by dragging. The page searches
  templates, groups them by animal and sorts them.

## What it demonstrates

- **Real persistence everywhere** — SQLite via `drift`: a native library on
  desktop and mobile, WebAssembly in the browser. The storage card on the
  platform-proof screen reports which engine a given target actually got.
- **Platform proof screen** — each target reports its own OS, version, device,
  renderer and build mode. Screenshot it on six platforms and the set of
  screenshots is the deliverable. It lives under **Developer**, which exists
  only in debug builds (`flutter run`) and is compiled out of release.
- **One responsive layout** — navigation switches between a bottom bar, a
  collapsed rail and an extended rail purely on window width, so a phone, a
  tablet, a desktop window and a browser tab are all served by the same code.
- **Both input models** — mouse hover, physical keyboard shortcuts and
  pull-to-refresh, because desktop and mobile fail in different ways.
- **Federated plugins resolve everywhere** — `device_info_plus` and
  `package_info_plus` each have a distinct native implementation per platform
  behind a single Dart API.

## Installation

### 1. Flutter

Pinned to **3.47.9** stable (Dart 3.13.7) — the same version
`.github/workflows/ci.yml` installs. Other versions will likely work, but CI is
the arbiter, so match it before investigating anything strange. Upgrading is a
deliberate change: bump `FLUTTER_VERSION` in the workflow in the same commit.

Use [Flutter's install guide](https://docs.flutter.dev/get-started/install) for
your OS, or on Linux take the tarball directly:

```bash
curl -O https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.9-stable.tar.xz
mkdir -p ~/development
tar -xf flutter_linux_3.47.9-stable.tar.xz -C ~/development
echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

`flutter --version` should report `3.47.9 • channel stable`.

### 2. The project

```bash
git clone https://github.com/skrog56/property-management-app.git
cd property-management-app
flutter pub get
```

At this point `flutter run -d chrome` already works — web needs nothing beyond
Flutter and a Chrome install. Every other target needs its host toolchain.

### 3. Toolchain, per target you intend to build

Run `flutter doctor -v` and fix what it reports. Targets your OS cannot build at
all are simply **absent** from its output rather than listed as failures — no
Xcode section on Linux is correct, not a problem to solve.

Install only what you need:

#### Linux desktop

```bash
sudo apt install -y clang cmake ninja-build pkg-config \
  libgtk-3-dev liblzma-dev libstdc++-12-dev
```

#### Android

Two pieces: the SDK, and **JDK 17** — Gradle rejects JDK 8.

Android Studio bundles both and is the easy path. For a CLI-only install, take
`commandlinetools-linux-*.zip` from
[developer.android.com/studio](https://developer.android.com/studio#command-line-tools-only),
then:

```bash
mkdir -p ~/Android/Sdk/cmdline-tools
unzip commandlinetools-linux-*.zip -d ~/Android/Sdk/cmdline-tools
mv ~/Android/Sdk/cmdline-tools/cmdline-tools ~/Android/Sdk/cmdline-tools/latest

# Add both to ~/.bashrc — Flutter looks for ANDROID_HOME, and the second
# puts adb and sdkmanager on PATH.
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"

sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"
sdkmanager --licenses    # must be accepted or builds fail
```

If JDK 17 is not your system default, point Flutter at it rather than switching
the default and disturbing other tooling:

```bash
sudo apt install -y openjdk-17-jdk
flutter config --jdk-dir /usr/lib/jvm/java-17-openjdk-amd64
```

This setting is global to your Flutter install, not to this repo, and is what to
check first if Gradle ever complains about a Java version.

#### Windows desktop

Visual Studio 2022 with the **Desktop development with C++** workload. The
Build Tools edition is enough; the full IDE is not required.

#### macOS and iOS

Xcode from the App Store, then:

```bash
sudo xcodebuild -runFirstLaunch
sudo gem install cocoapods
```

First build of either target runs a CocoaPods step and takes noticeably longer
than later ones.

To run on a **physical** iPhone or iPad, open `ios/Runner.xcworkspace` in Xcode
and select a team under Signing & Capabilities. A free Apple ID is sufficient
for development builds — the CI iOS build uses `--no-codesign` precisely so that
no paid Developer account is needed just to prove the target compiles.

## Running it

| Target  | Command                   | Host needed                                |
| ------- | ------------------------- | ------------------------------------------ |
| Web     | `flutter run -d chrome`   | any                                        |
| Linux   | `flutter run -d linux`    | Linux + GTK toolchain                      |
| Android | `flutter run -d <device>` | any + Android SDK, JDK 17                  |
| Windows | `flutter run -d windows`  | Windows + Visual Studio 2022 (Desktop C++) |
| macOS   | `flutter run -d macos`    | macOS + Xcode                              |
| iOS     | `flutter run -d <device>` | macOS + Xcode                              |

`flutter devices` lists what is currently attached and its device ID.

Flutter compiles to native binaries, so **each target must be built on its own
OS**. There is no cross-compiling to Windows from Linux, or to iOS/macOS from
anything but a Mac. The CI matrix exists precisely to cover that.

Release builds, should you want the artefacts locally:

```bash
flutter build web | linux | apk | windows | macos --release
flutter build ios --release --no-codesign
```

## Checks

```bash
flutter analyze
flutter test
```

After editing the schema in `lib/data/tables.dart`, regenerate the drift code:

```bash
dart run build_runner build
```

`flutter build web` is worth running before trusting any change under
`lib/data/` — it is the only check that catches a `dart:io` import leaking into
shared code, which breaks the web target at compile time.

## Versioning and history

- [`CHANGELOG.md`](CHANGELOG.md) — what changed, in Keep a Changelog format,
  plus the semver and build-number policy. The version lives in `pubspec.yaml`
  and is displayed in the running app, so any build is identifiable from a
  screenshot.
- [`JOURNAL.md`](JOURNAL.md) — a dated narrative of what happened and why:
  decisions, dead ends and open questions.

## CI

`.github/workflows/ci.yml` builds all six targets on `ubuntu`, `windows` and
`macos` runners and uploads each artifact. iOS builds with `--no-codesign`, so
no Apple Developer account is required to prove the target compiles.

> On a **private** repository GitHub bills Windows minutes at 2x and macOS at
> **10x**. A public repository is free. The workflow gates every build behind a
> passing `analyze` job and cancels superseded runs to limit the damage either
> way.

## Going to production

**None of this is configured.** The pilot builds release binaries but nothing
here is distributable: CI uploads raw build output, and the Android release type
is still signed with debug keys. This section is the map, not a pipeline — it
exists so the cost of shipping is visible before anyone commits to it.

Worth being blunt about the shape of the problem: "deploy" is six independent
channels, not one. Each has its own account, its own signing story and its own
review queue. Nothing about proving the app *builds* everywhere makes shipping
it everywhere a single step.

### What every target needs first

- **A build number that moves.** `pubspec.yaml` is `0.1.0+1` and has never been
  incremented. Play and TestFlight both reject an upload whose build number does
  not exceed the last one accepted — see the versioning policy in
  [`CHANGELOG.md`](CHANGELOG.md).
- **A display name.** All six show **Property Management App** — the Android
  manifest label, both Apple bundle-name keys, the Linux and Windows window
  titles, and the web title and manifest. Executable and bundle *filenames*
  stay `property_management_app` on Linux and Windows, deliberately: those are
  paths, and spaces in them are hostile to shells and scripts.
- **Application ID.** All six now share `com.skrog.propertyManagementApp`. On
  Android and Apple platforms this is **permanent from first publication**; it
  cannot be changed later without becoming a separate listing.

### Accounts and costs

| Channel                | Requires                                     |
| ---------------------- | -------------------------------------------- |
| Google Play            | Play Console account, one-off registration fee |
| App Store / TestFlight | Apple Developer Program, billed annually     |
| macOS outside the store| Same Apple membership, for a Developer ID cert |
| Windows                | Code-signing certificate (optional but see below) |
| Linux / web            | No account; hosting or a repository only     |

The Apple membership is unavoidable for iOS in any form — including handing a
build to a tester. CI builds iOS with `--no-codesign` precisely because that
proves compilation without one, but that artifact cannot be installed anywhere.

### Android → Play

Release builds currently use the debug keystore
(`android/app/build.gradle.kts`), which Play rejects. Shipping needs an upload
keystore, kept out of git:

```bash
keytool -genkey -v -keystore ~/upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Reference it from `android/key.properties` (gitignored), and replace the debug
`signingConfig` with one reading that file. Then build an **app bundle**, not an
APK — Play requires `.aab`:

```bash
flutter build appbundle --release
```

Enrol in Play App Signing when creating the listing. Without it, losing the
keystore permanently ends your ability to update the app; with it, Google holds
the app-signing key and only the upload key is yours to lose.

The main manifest asks for `INTERNET`, for the map, and coarse and fine
location, for *My location*. Only the debug and profile manifests had
`INTERNET` before the map, so a release build without it here draws no tiles.
Play's Data safety form has to declare the location, used only while the app
is open and never stored.

### iOS → App Store / TestFlight

Needs a team selected under Signing & Capabilities in `ios/Runner.xcworkspace`,
then:

```bash
flutter build ipa --release
```

Upload the `.ipa` via Xcode or Transporter. TestFlight review is lighter than
App Store review but is still a review. Distributing to devices you own without
any of this is possible only through a free personal team, whose builds expire
after seven days.

`NSLocationWhenInUseUsageDescription` in `ios/Runner/Info.plist` is the reason
shown when *My location* first asks. Without it iOS refuses without asking.

### macOS

Two routes, and they differ more than they look:

- **Outside the store** — sign with a Developer ID certificate, then
  **notarize** with `xcrun notarytool`. Unnotarized apps are refused by
  Gatekeeper on any machine that did not build them.
- **Mac App Store** — a separate provisioning profile and full review.

Both entitlements files enable the app sandbox, so the app may do only what they
list: `com.apple.security.network.client` for the map's tiles and place search,
`files.user-selected.read-write` for saving an export and importing boundaries,
and `com.apple.security.personal-information.location` for *My location*, which
`NSLocationUsageDescription` in `Info.plist` explains to the user. A sandboxed
build missing one fails silently rather than loudly: without the first, the map
draws without its tiles.

### Windows

No store account is required; `build/windows/x64/runner/Release/` can be zipped
and shipped. Two caveats:

- The folder is the unit — `.exe` plus its DLLs and `data/`. The executable
  alone does not run.
- Unsigned binaries trigger SmartScreen warnings until the download builds
  reputation. A code-signing certificate avoids that; an EV certificate avoids
  the reputation-building period as well.

For a real installer, `msix` (pub package) or MSI tooling wraps the same output.

### Linux

*My location* asks GeoClue over D-Bus, which most desktop distributions run.
Without it the map says the location isn't available, and everything else
works.

`build/linux/x64/release/bundle/` is likewise a directory, not a single binary.
Packaging options in rough order of effort: tarball, `.deb`, then Flatpak or
Snap if you want sandboxed distribution and automatic updates. The GTK
application ID in `linux/CMakeLists.txt` is what desktop integration keys off.

### Web

The simplest target by a wide margin — `build/web/` is static files, servable
from any static host with no runtime.

```bash
flutter build web --release                      # served from the domain root
flutter build web --release --base-href /app/    # served from a subpath
```

`web/index.html` carries a `$FLUTTER_BASE_HREF` placeholder, so getting the
base href wrong is the usual cause of a blank page behind a reverse proxy.
Flutter also emits a service worker, so a stale cache is the second usual cause
— serve `flutter_service_worker.js` and `index.html` with no-cache headers and
let the fingerprinted assets cache normally.

The app uses path URLs (`/properties/<id>`), not `#/` hash URLs, so the host
must answer any unknown path with `index.html`; otherwise a refresh or shared
link gets a 404. Most static hosts have a one-line rewrite rule for this. For
Vercel, which builds this repo from `main`, it is `vercel.json` at the repo
root. On GitHub Pages, which has none, copy `index.html` to `404.html` in the
build.

### What CI would need

`.github/workflows/ci.yml` builds and uploads artifacts on push to `main` and
on pull requests, and only analyses and tests a push to `dev`. It
has no tag trigger, no release job and no secrets. Turning it into a release
pipeline means at minimum: a `push: tags:` trigger, the Android keystore and
Apple certificates as encrypted secrets, and a build-number source — commonly
`--build-number=${{ github.run_number }}` so uploads are monotonic without
hand-editing `pubspec.yaml`.

None of that is worth building until there is something to ship.

## Layout

```
lib/
  app/          MaterialApp, theme, shell wiring
  shell/        Adaptive scaffold, Material 3 breakpoints, the drill-down route,
                the breadcrumb bar every page uses
  data/         Drift schema, repository, platform-specific connection
  features/
    home/             Where the app opens: everything at a glance
    properties/       Three tiers: properties → paddocks → one paddock's livestock
    map/              The map: shapes and head counts, drawing and importing
                      boundaries, finding a place, my location
    transfers/        The movement form — one dialog, four kinds — and the
                      shortcuts on a mob: Record death, ready to sell
    tags/             Tag search and pages, tag entry, tagging a mob
    activity/         The ledger, rendered
    templates/        The template editor, with search and animal icons
    developer/        Debug-only tools: data, overlays, overrides, log
    platform_proof/   The evidence screen and fact gathering
    about/            What the app covers and what it does not
```

### Two rules worth knowing

**`dart:io` only behind a conditional import.** It does not exist in a browser,
and its absence is a _compile-time_ failure on web — so a runtime
`if (!kIsWeb)` guard does not help; the build never gets that far. Reaching for
it is the most common way a Flutter app quietly stops being cross-platform. It
may appear only in a branch the web build cannot reach, as in
`lib/data/connection/`. `path_provider` falls under the same rule, since its API
returns `dart:io` `Directory` objects.

Related: on web, `defaultTargetPlatform` reports the _host_ OS — it returns
`TargetPlatform.linux` for Chrome on Linux. Always test `kIsWeb` first.

**Head counts are derived, never stored.** `movements` is append-only, and a
paddock's count is a fold over it. Never add a `head` column to `paddocks`, and
never update a movement in place — the ledger is what will make offline sync
tractable when it lands. Tag locations follow the same rule: a tag is wherever
its latest movement left it, and nothing stores where it is.

### Web needs two extra files

`web/sqlite3.wasm` and `web/drift_worker.js` come from the
[drift release](https://github.com/simolus3/drift/releases) matching the pinned
version. They are committed. Without them the web build compiles and then fails
at runtime, so re-download both when upgrading drift.

## Not yet proven

Camera and QR tag scanning. The map's tiles, place search and *My location*
are built and tested, but not yet seen working on each target's device —
location least of all, since each platform asks for it its own way. Tag numbers can be
typed, pasted, or sent by a reader that acts as a keyboard, which needs nothing
platform-specific; reading them by camera is still unbuilt. Offline-first storage
was the big one and is now settled — `drift` gives real SQLite on all six —
but multi-device **sync** is a different problem and remains entirely unbuilt,
along with accounts, roles and admin approvals.
