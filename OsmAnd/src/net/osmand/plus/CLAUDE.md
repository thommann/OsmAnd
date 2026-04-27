# OsmAnd Main Android App — `net.osmand.plus`

Root of the main Android application source. Everything from `OsmandApplication` and `MapActivity` to all feature packages lives here.

## Application Entry Points

- `OsmandApplication.java` — `MultiDexApplication` subclass, owns 60+ singleton subsystems
- `AppInitializer.java` — sequential startup orchestrator; initialization order is a hard dependency contract
- `activities/MapActivity.java` — primary Activity (~1,750 LOC); never extend it, compose via helpers instead

## Key Architectural Rules

**Service locator, not DI.** Every subsystem is accessed via:
```java
OsmandApplication app = (OsmandApplication) context.getApplicationContext();
app.getRoutingHelper(); // never cache across Activity recreation
```

**God Activity via composition.** `MapActivity` delegates to `MapActivityActions`, `DashboardOnMap`, `MapFragmentsHelper`, `TrackballController`. Add new map-screen concerns as composition objects that receive `MapActivity this`, not as `MapActivity` subclasses.

**Listener lifecycle.** Every `OsmandPreference.addListener(listener)` call requires the listener be stored as an instance field — lambdas are `WeakReference`-held and immediately GC'd if not retained:
```java
private final StateChangedListener<Boolean> myListener = val -> updateUI();
preferences.MY_PREF.addListener(myListener); // field keeps it alive
```
Remove in symmetric lifecycle method (always `removeListener` in `onPause` if registered in `onResume`).

**Static menu singletons.** `mapContextMenu`, `mapRouteInfoMenu`, `trackDetailsMenu` are `private static final` — they survive rotation. Each `onCreate()` calls `menu.setMapActivity(this)` to rebind. Never hold a raw `MapActivity` reference inside these menus across rotation.

**Ephemeral settings bus.** `OsmandSettings.setMapLocationToShow(lat, lon, zoom, desc)` is a one-shot mechanism — the method name ends with `AndClear` by convention. Used by `GeoIntentActivity` to pass destinations to `MapActivity` without a direct reference.

## Subsystem Z-Order for Map Layers

Layers registered in `views/layers/MapLayers.java` with two z-values (legacy Canvas, OpenGL):
- `0.05–0.30`: Base tiles (raster, vector)
- `0.70–0.90`: Data overlays (routes at 0.7, GPX at 0.9, weather at 0.80–0.82)
- `2.0–3.5`: Points (POI at 2.5, AIDL layers at 3.5)
- `5.0–8.0`: UI chrome (context menu at 8, text labels at 5.95)

To add a layer: call `mapView.removeLayer(existing)` before `addLayer(new, legacyZ, openGlZ)` to prevent duplicates when toggled.

## Plugin Registration Checklist

To add a new plugin:
1. Extend `OsmandPlugin` in `plugins/<featureName>/`
2. Register preferences in constructor (constructor runs even when disabled)
3. Add `WidgetType` enum values before `createWidgets()` references them
4. Call `PluginsHelper.createLayers()` hook to inject map layers
5. Register `QuickActionType` in `PluginsHelper.updateActionTypes()`
6. Link settings screen via `getSettingsScreenType()`

`init(activity)` is called with `activity=null` at app startup — never access `MapActivity` from `init()`. Use `mapActivityCreate(activity)` instead.

## Fragment Patterns

All fragments must extend one of:
- `BaseOsmAndFragment` — standard full-screen fragments
- `MenuBottomSheetDialogFragment` — bottom sheets with a typed item list; subclasses implement `createMenuItems(Bundle)`
- `BottomSheetDialogFragment` — custom bottom sheets

Fragment theming: `ContextThemeWrapper(requireActivity(), getDialogThemeId())` in `BaseOsmAndDialogFragment` — **never** `setStyle()` (breaks window animation).

Fragment show pattern:
```java
MyFragment.showInstance(getSupportFragmentManager(), param);
// NOT: new MyFragment().show(fm, TAG)
```

## Threading

| Mechanism | When to use |
|-----------|-------------|
| `app.runInUIThread(runnable)` | Marshal from background to main thread |
| `OsmAndTaskManager.executeTask()` | Background one-shot tasks |
| `AsyncTask` (existing pattern) | Legacy; don't add new AsyncTask subclasses |
| `Handler + HandlerThread` | Sustained background loops |
| Kotlin coroutines | `OsmAnd-shared` only — not used in the Android module |

## New Strings

New user-visible strings go at the **beginning** of `OsmAnd/res/values/strings.xml`. This file has 4255+ changes and 144 contributors — it is the translation source for Weblate. Printf placeholders (`%s`, `%1$d`) must be consistent across all locale files or `validateTranslations` will hard-fail.

## Gotchas

- `AppInitializer.onCreateApplication()` initialization order is a hard dependency graph — inserting a new subsystem requires tracing what it calls in its constructor.
- `OsmandSettings` preferences read via `pref.get()` return the value for the **current** `ApplicationMode`. Iterating profiles requires `pref.getModeValue(mode)` for each mode explicitly.
- `MapActivity.onCreate()` has a 50ms performance budget (log warning only). Defer anything that can wait to `onResume()` or a post-init callback.
- `RestartActivity.isRestartProcess()` causes `OsmandApplication.onCreate()` to return early — no subsystems are initialized. Code after this check does not run on restart.
- Native core (`initNativeCore()`) must be called **after** `reloadIndexesOnStart()`. Never parallelize these two steps.
