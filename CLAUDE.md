# OsmAnd

Open-source offline map and navigation Android app based on OpenStreetMap data. Distributed via Google Play, Huawei AppGallery, Amazon Appstore, and F-Droid.

## Quick Reference

| Task | Command |
|------|---------|
| Build debug APK (CI-verified) | `./gradlew assembleNightlyFreeLegacyFatDebug` |
| Build debug (all variants) | `./gradlew assembleDebug` |
| Build release | `./gradlew assembleRelease` |
| Compile Kotlin only | `./gradlew :OsmAnd:compileDebugKotlin` |
| Compile OsmAnd-java | `./gradlew :OsmAnd-java:compileJava` |
| Build OsmAnd native core | `./gradlew buildOsmAndCore` |
| Collect external resources | `./gradlew collectExternalResources` |
| Build shared AAR | `./gradlew :OsmAnd-shared:bundleDebugAar` |
| Publish shared to Ivy | `./gradlew :OsmAnd-shared:publishIvyOsmAndSharedAndroidPublicationToIvyRepository` |
| Run unit tests | `./gradlew test` |
| Run instrumented tests | `./gradlew connectedAndroidTest` |
| Run OsmAnd instrumented tests | `./gradlew :OsmAnd:connectedAndroidTest` |
| Validate translations | `./gradlew validateTranslations` |
| Lint (non-blocking) | `./gradlew lint` |
| Download world mini-basemap | `./gradlew downloadWorldMiniBasemap` |
| Download stars DB | `./gradlew downloadStarsDb` |
| Collect voice assets | `./gradlew collectVoiceAssets` |
| Collect fonts | `./gradlew collectFonts` |
| Copy icons | `./gradlew copyIcons` |

**CRITICAL: Never run Gradle build tasks without explicit user instruction** (per AGENTS.md §9).

The CI-verified build requires 7 companion repositories checked out alongside this one: `OsmAnd-resources`, `OsmAnd-core`, `OsmAnd-core-legacy`, `OsmAnd-build`, `OsmAnd-tools`, `OsmAnd-misc`. See `.github/workflows/build-debug-apk.yml`.

## Architecture

### Overview

OsmAnd is a monorepo with five primary modules: `OsmAnd` (the main Android app, ~800 source files), `OsmAnd-java` (platform-independent core algorithms in Java — binary .obf parsing, routing engine, search), `OsmAnd-shared` (Kotlin Multiplatform library targeting Android/iOS/JVM — GPX processing, units, OBD, BLE), `OsmAnd-api` (public AIDL interface for third-party IPC), and `OsmAnd-telegram` (Telegram location-sharing companion app). Three legacy plugin stubs exist under `plugins/` (Nautical, SRTM, Skimaps) that are now integrated into the main app.

Languages: XML 47.6%, Java 43.9%, Kotlin 8.1%. Kotlin is preferred for new code; the plugin system has notable Kotlin adoption (astronomy, OBD plugins) while legacy subsystems remain Java. All KMP shared code lives in `OsmAnd-shared`.

There is **no DI framework**. The entire application is wired through `OsmandApplication` (extends `MultiDexApplication`), which owns 60+ lazily-initialized singleton subsystems accessible via `app.getXxx()` calls. Initialization is orchestrated by `AppInitializer` in a strict sequential order — changing that order causes NPEs or race conditions.

Map rendering runs on two parallel pipelines: a legacy Android Canvas path and a modern native OpenGL path via the C++ `OsmAndCore` library (JNI). Both are live simultaneously; canvas pipeline layers implement `onDraw()/onPrepareBufferImage()`, OpenGL layers implement `MapRendererViewListener`.

All offline map data is stored in proprietary `.obf` (OsmAnd Binary Format) files — pre-indexed protobuf-encoded binary files covering map geometry, POIs, addresses, transport, and routing data. The binary reader (`BinaryMapIndexReader`) is blocking I/O and must never run on the main thread.

### Directory Structure

```
OsmAnd/                         Main Android app module
  src/net/osmand/plus/          Application source root (~800 files)
    activities/                 MapActivity and base Activity hierarchy
    plugins/                    20+ built-in plugins (weather, astronomy, OBD, …)
    views/                      Map rendering views, layers, HUD controls
      layers/                   Individual map layers (GPX, routes, POI, …)
        base/                   OsmandMapLayer, BaseMapLayer abstractions
        geometry/               GeometryWay path-drawing framework
        core/                   OpenGL JNI tile providers
      mapwidgets/               Widget system (155+ widgets, 4 panels)
        configure/              Widget configuration UI
        widgets/                Concrete widget implementations
        widgetstates/           Per-profile widget preference state
    settings/                   Settings system
      backend/                  OsmandSettings registry, ApplicationMode, preferences
      fragments/                Settings screen fragments
      bottomsheets/             Per-preference edit dialogs
    routing/                    Route calculation orchestration
    track/                      GPX track display and editing
    mapcontextmenu/             Long-press context menu system
    search/                     Search UI
    download/                   Map download management
    backup/                     OsmAnd Cloud backup/restore
    myplaces/                   Favorites and tracks library
    helpers/                    40+ domain helpers
    base/                       Base Fragment/Dialog hierarchy
    card/                       Reusable card UI components
    widgets/                    Reusable Android view components
  res/values/strings.xml        English string resources (add new strings HERE, at the top)
  res/values-XX/strings.xml     Translated strings (managed via Weblate)
  src-google/                   Google Play-specific implementations
  src-huawei/                   Huawei AppGallery-specific implementations
  test/java/                    Instrumented UI tests (Espresso, JUnit4)
  lint.xml                      Lint rules (abortOnError false)
OsmAnd-java/
  src/main/java/net/osmand/
    binary/                     .obf binary file reader/writer
    router/                     Core routing engine (Dijkstra/A*)
    search/core/                Search engine (address, POI, route)
    data/                       Core data models (LatLon, Amenity, City, …)
    gpx/                        GPX parsing/writing (being migrated to OsmAnd-shared)
    osm/                        OSM primitive model, POI taxonomy, OAuth
    render/                     Rendering style rule parser/evaluator
    util/                       Stateless geo-math utilities
  src/test/java/                Unit tests (JUnit4, JSON fixtures)
OsmAnd-shared/
  src/commonMain/kotlin/        KMP common code (GPX, routing colorization, OBD, units)
  src/androidMain/kotlin/       Android platform actuals
  src/iosMain/kotlin/           iOS platform actuals
  src/commonTest/kotlin/        KMP shared tests
OsmAnd-api/
  src/net/osmand/aidlapi/       Public AIDL API (stable contract, binary-compatible)
OsmAnd-telegram/
  src/net/osmand/telegram/      Telegram location-sharing companion app
plugins/
  Osmand-Nautical/              Legacy stub (integrated into main app)
  Osmand-SRTMPlugin/            Legacy stub
  Osmand-Skimaps/               Legacy stub
```

### Module Dependency Rules

`OsmAnd-java` has no Android dependency — it runs on plain JVM. `OsmAnd-shared` is KMP and must never import `android.*` in `commonMain`. `OsmAnd` (Android app) may depend on all other modules. `OsmAnd-api` is standalone — it never imports from `OsmAnd-java` or `OsmAnd-shared`. The `OsmAnd-telegram` module consumes `OsmAnd-api` for AIDL IPC.

### Application Initialization

Initialization order in `AppInitializer.onCreateApplication()` is load-bearing:

1. `OsmandSettings` (settings registry) — must be first
2. `ResourceManager` (map index cache) — before `LocationProvider`
3. `RoutingConfiguration` (routing profiles) — before `RoutingHelper`
4. `PluginsHelper.initPlugins()` — all plugins constructed (with `activity=null`)
5. Background phase: `reloadIndexesOnStart()` → `initNativeCore()` (order mandatory)

Never add subsystems between these steps without tracing the dependency graph. `AppInitializer` fires `AppInitEvents` milestones; components that need indexes loaded must wait for `APP_INITIALIZED` via `AppInitializeListener`.

### Build Flavors

Three-dimensional flavor matrix: **version** (nightlyFree, androidFull, gplayFree, gplayFull, huawei) × **ABI** (armv7, arm64, x86, armonly, fat) × **core** (legacy, opengl). The fat+legacy variant is used for local development. Store-specific code lives in `src-google/` (Google Play billing, review prompts) and `src-huawei/` (Huawei IAP, AGConnect). A bug fix in billing or analytics **must** be applied in both source sets.

The `versionCode` is overridden by the `APK_NUMBER_VERSION` environment variable on CI. `targetSdk 35 / minSdk 24 / compileSdk 35`.

## Patterns and Conventions

### Service Locator via OsmandApplication

The app has no DI framework. All subsystems are accessed as:
```java
OsmandApplication app = (OsmandApplication) context.getApplicationContext();
app.getRoutingHelper().recalculateRouteDueToSettingsChange();
```

Subsystem fields on `OsmandApplication` are `public` and non-null after `AppInitializer` completes. Never cache a subsystem reference across Activity recreation — always re-fetch via `getApplication()`.

### Plugin Architecture

Optional features are plugins. Every plugin:
1. Extends `OsmandPlugin` (see `OsmAnd/src/net/osmand/plus/plugins/OsmandPlugin.java`)
2. Registers preferences in its constructor (not in `init()`)
3. Overrides only the lifecycle hooks it needs (`registerLayers`, `createWidgets`, `mapActivityCreate`, etc.)
4. Is registered in `PluginsHelper.updateActionTypes()` for quick actions

The constructor is called for **all** plugins at startup, even disabled ones — keep constructors to preference registration only. `init()` is called with `activity=null` during app start; never touch `MapActivity` from `init()`. Use `mapActivityCreate()` for that.

To add a new layer from a plugin: store the layer as a field, call `mapView.removeLayer(oldInstance)` before `addLayer(newInstance, zOrder, openGlZOrder)` to prevent duplicates.

### Settings System

Settings are typed `OsmandPreference<T>` instances — public final fields on `OsmandSettings`:

```java
// Profile-scoped (per navigation mode):
registerBooleanPreference("enable_feature", false).makeProfile().makeShared().cache()
// Global (single value across all modes):
registerBooleanPreference("global_toggle", true).makeGlobal().makeShared()
```

- `.makeProfile()` stores the value in `net.osmand.settings.<modeKey>` SharedPreferences
- `.makeGlobal()` stores in `net.osmand.settings` (shared across all modes)
- `.makeShared()` includes in backup/export
- `.cache()` only for preferences read every frame; cache invalidates only on mode switch

Preference keys must be **globally unique** across all ~400 entries in `OsmandSettings` — no namespace enforcement. Use `pref.get()` for current mode value; `pref.getModeValue(mode)` for a specific profile. All SharedPreferences writes use synchronous `commit()` — avoid calling `set()` in tight loops.

**Never** read `SharedPreferences` directly — always use the typed preference object.

### Observer / StateChangedListener

Preferences fire change events via `StateChangedListener<T>`:
```java
private StateChangedListener<Boolean> myListener = (val) -> updateUI();
settings.MY_PREF.addListener(myListener); // store in field — lambdas are GC'd immediately!
```

Listener lists use `WeakReference` — callers **must** keep a strong reference to the listener object.

### Fragment Hierarchy

All new fragments must extend:
- `BaseOsmAndFragment` (or `BaseFullScreenFragment`, `BaseNestedFragment`) for regular fragments
- `MenuBottomSheetDialogFragment` for bottom sheets with item lists
- `BottomSheetDialogFragment` for custom bottom sheets

Fragment creation always uses a `showInstance(FragmentManager, ...)` static factory — never instantiate and add manually. Theming via `ContextThemeWrapper` in `BaseOsmAndDialogFragment`, **not** via `setStyle()` (which overrides window animation flags).

### Map Layers

Layers registered in `MapLayers.createLayers()` with two z-orders (legacy Canvas + OpenGL):
- `0.05–0.30`: Base raster/vector tiles
- `0.70–0.90`: Data overlays (routes, GPX, weather)
- `2.0–3.0`: POI, favorites, markers
- `5.0–8.0`: UI layers (context menu, text labels)

OpenGL z-orders are often negative. Never use a z-value already taken by an existing layer — check `MapLayers.createLayers()` first. Touch events iterate in **reverse** z-order (highest first).

### Async Work Model

The project uses `AsyncTask` (deprecated but not yet migrated) + `Handler`-based threading:
- `app.runInUIThread(runnable)` — post to main thread from background
- `OsmAndTaskManager.executeTask()` — for background tasks (prefer over raw `Thread`)
- `HandlerThread` — for sustained background loops
- No Kotlin coroutines in the Android app module (coroutines are in `OsmAnd-shared` only)

### New Strings

All new user-visible strings go at the **beginning** of `OsmAnd/res/values/strings.xml`. This is the source of truth for Weblate translation management.

### Logging

Every class declares:
```java
private static final Log LOG = PlatformUtil.getLog(MyClass.class);
```
Never use `android.util.Log` directly in core classes. The `LOG` constant should be uppercase (a handful of legacy files use lowercase `log`).

### Coordinate Systems

Four coordinate systems coexist — never mix them:
- **WGS84 LatLon** (user-facing): `double lat, lon`
- **31-bit tile integers** (compact storage): `int x31, y31` — convert via `MapUtils.get31TileNumberX/Y()`
- **Zoom-24 tile integers** (transport stops): `int x, y` at zoom 24
- **Screen pixels** (rendering): `float px, py` in `RotatedTileBox`

`RotatedTileBox` is the canonical coordinate converter — use its methods, never compute manually.

### Rendering Styles

Map visual properties (colors, line widths, icons) live in `resources/rendering_styles/` XML files, **not** in Java/Kotlin code. Hardcoding colors breaks the user-selectable style system and night/day mode. Contour attribute name strings (e.g., `"weatherTempContours"`) must match native render style keys exactly — typos fail silently.

## Development Workflow

### Building and Running

The default local build variant is `nightlyFreeLegacyFatDebug`. This does not require companion repos if using pre-built native libraries. To build fully from source requires all 7 companion repos from CI workflow.

Icons, fonts, and voice assets are sourced from `../../resources/` via Gradle tasks (`collectExternalResources`, `collectVoiceAssets`, `collectFonts`, `copyIcons`) — they are **not** committed to `res/`. Run these tasks after a fresh checkout.

### Testing

Tests live in `OsmAnd/test/java/` (not co-located with source). All extend `AndroidTest` base class. UI tests use `@LargeTest + @RunWith(AndroidJUnit4.class) + ActivityTestRule<MapActivity> + Espresso`.

`OsmAnd-java` tests in `src/test/java/` use JUnit4 with JSON fixtures. OBF binary map files are **not** in Git — run `./gradlew collectTestResources` before first test run. Native tests (`*NativeTest`) silently pass (0 tests run) when the native library is absent.

### Tooling

- **Android Lint**: `abortOnError false` — lint never blocks the build. Only API level compatibility checks are active.
- **Translation validator**: `./gradlew validateTranslations` — **hard failure** on printf placeholder mismatch between English and translated `strings.xml`. Run before PRs that add string format args.
- **Gradle wrapper validation**: CI-enforced on every push. Update wrapper only via `./gradlew wrapper --gradle-version X.Y.Z`.
- **Dependency review**: CI blocks PRs introducing CVE-affected dependencies.

## Things to Know

**Initialization order is a contract.** `AppInitializer.onCreateApplication()` is an ordered dependency graph. Inserting a new subsystem requires tracing which existing subsystems it calls in its constructor.

**Two billing implementations.** `src-google/net/osmand/plus/inapp/InAppPurchaseHelperImpl.java` and `src-huawei/net/osmand/plus/inapp/InAppPurchaseHelperImpl.java` are parallel. A fix in one requires the same fix in the other.

**AIDL method ordering is immutable.** `IOsmAndAidlInterface.aidl` has a comment at line 124: "NOTE: Add new methods at the end of file!!!" — AIDL transaction codes are positional; inserting in the middle silently breaks all existing third-party apps.

**OBF files are blocking I/O.** `BinaryMapIndexReader` is not thread-safe and uses `RandomAccessFile`. Never call it from the main thread. Create one instance per thread.

**`distanceFromStart` in routing means seconds, not meters.** The field name in `BinaryRoutePlanner` is misleading — it is travel time in seconds.

**GPX classes in OsmAnd-java are deprecated.** `GPXFile`, `GPXUtilities`, `GPXTrackAnalysis`, `GpxParameter` are `@Deprecated`. New GPX work goes in `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/`.

**WeakReference listeners are silently dropped.** Every `addListener(lambda)` call where the lambda is not stored in an instance field will be GC'd immediately. This is the #1 cause of "listener never fires" bugs across the codebase.

**Profile-scoped preferences change on mode switch.** `pref.get()` returns the value for the **current** `ApplicationMode`. Code reading preferences while a profile loop is running silently sees wrong values.

**Plugin constructor runs for all plugins at startup.** Even disabled ones. Never put heavy work or Activity/UI access in a plugin constructor.

**Rendering dual-pipeline null guard.** `MapRendererView renderer = getMapRenderer(); if (renderer != null) { ... }` — the OpenGL renderer is null during startup and in Canvas mode. Missing this check causes NPEs on renderer mode toggle.

**The `before`/`after` segment split in MeasurementEditingContext.** In normal editing all points live in `before`; `after` is empty. `getPoints()` returns `getBeforePoints()`. Never access `after` directly except inside commands that explicitly handle split state.

**`RouteDataObject` and `BinaryMapDataObject` coordinates are incompatible.** They use different coordinate scales. Mixing them in spatial queries silently produces wrong results.

**`TransportStop.routesIds` must be sorted.** Binary search is used internally. Mutating this array without re-sorting breaks lookups silently.

**`Amenity.subType` is semicolon-delimited.** Use `getMainSubtype()` for display; `split(';')` for full enumeration. A plain `equals()` check misses multi-subtype POIs.

**Android 15 edge-to-edge enforcement.** Apps targeting SDK 35 must handle system bar insets. `OsmandMapTileView` controls must account for navigation bar overlap.

## Security-Critical Areas

These files require extra review — changes here affect billing, authentication, or data integrity:

| Path | Risk |
|------|------|
| `OsmAnd/src/net/osmand/plus/inapp/util/Security.java` | Google Play IAP RSA/SHA1 signature verification |
| `OsmAnd/src-huawei/net/osmand/plus/inapp/CipherUtil.java` | Huawei IAP RSA-SHA256 with embedded public key |
| `OsmAnd/src/net/osmand/plus/inapp/InAppPurchaseHelper.java` | `BILLING_USER_TOKEN`, `BACKUP_ACCESS_TOKEN` lifecycle |
| `OsmAnd/src-google/net/osmand/plus/inapp/InAppPurchaseHelperImpl.java` | Google Play token exchange |
| `OsmAnd/src/net/osmand/plus/plugins/osmedit/oauth/**` | OSM OAuth 1.0a authorization flow |
| `OsmAnd-java/src/main/java/net/osmand/osm/oauth/OsmOAuthAuthorizationClient.java` | Core OAuth client shared across modules |
| `OsmAnd/src/net/osmand/plus/backup/BackupHelper.java` | Cloud backup `BACKUP_ACCESS_TOKEN` management |
| `OsmAnd/src/net/osmand/plus/settings/datastorage/StorageMigration*.java` | Filesystem migration — bugs silently corrupt user map data |
| `OsmAnd-api/src/net/osmand/aidlapi/**/*.aidl` | Public AIDL contract — changes break third-party plugins |
| `gradle/wrapper/gradle-wrapper.jar` | Supply-chain integrity (validated by CI) |
| `.github/workflows/*.yml` | CI/CD pipelines — never disable wrapper-validation or depsreview |

Never commit: `keystores/*.keystore` (production), `agconnect-services.json`, `OsmAndHms.jks`. These are in `.gitignore`.

## Domain Terminology

| Term | Meaning |
|------|---------|
| OBF | OsmAnd Binary Format — proprietary indexed binary map file (`.obf`) |
| ApplicationMode | Navigation profile (Car, Bike, Pedestrian, etc.); each has isolated preferences |
| RotatedTileBox | Snapshot of current viewport: zoom, rotation, center, pixel dimensions |
| MapLayer | Self-contained rendering unit added to `OsmandMapTileView` with a z-order |
| DrawSettings | Per-frame rendering context (nightMode, density, updateVectorRendering) |
| SelectedGpxFile | Runtime wrapper around a `GpxFile` with analysis cache and filter decoration |
| OsmandPlugin | Abstract base for optional features; extend to add map layers, widgets, menu items |
| WidgetType | Enum that serves as both type registry and factory key for all map widgets |
| QuickAction | Shortcut button on the floating action toolbar; one class per action |
| GpxDisplayGroup | Tree node in the track display model (TrackDisplayGroup / RouteDisplayGroup / PointsDisplayGroup) |
| ConnectedApp | Per-package isolation context in the AIDL service layer |
| AidlParams | Base class for all AIDL data objects — uses Bundle indirection for Parcel serialization |
| 31-bit tile coords | Zoom-independent integer coordinate system; convert via `MapUtils.get31TileNumberX/Y()` |
| TurnType | Static int constants (not enum) for turn codes — JNI-compatible with C++ routing engine |
| SearchPhrase | Immutable value object representing a parsed search query — mutate by replacing |
| RouteService | Enum selecting routing backend (offline vector, BRouter, online, GPX-follow) |

