# OsmAnd Plugin System — `net.osmand.plus.plugins`

All optional features are plugins extending `OsmandPlugin`. `PluginsHelper` is the static registry and lifecycle fan-out.

## Plugin Lifecycle Hooks

`OsmandPlugin` provides empty defaults for all hooks — override only what you need:

| Method | When called | Thread | Notes |
|--------|-------------|--------|-------|
| Constructor | App startup (always, even if disabled) | Main | Preference registration only |
| `init(app, activity)` | Plugin enabled; `activity=null` at startup | Main | Never touch `MapActivity` |
| `disable(app)` | Plugin disabled | Main | Clean up resources |
| `mapActivityCreate(activity)` | Every `MapActivity.onCreate()` | Main | Safe for Activity access |
| `mapActivityResume(activity)` | `MapActivity.onResume()` | Main | Register sensors/receivers |
| `mapActivityPause(activity)` | `MapActivity.onPause()` | Main | Unregister sensors/receivers |
| `registerLayers(MapActivity, OsmandMapTileView)` | Layer creation phase | Main | Call `removeLayer` before `addLayer` |
| `createWidgets()` | Widget initialization | Main | Before `createMapWidgetForParams()` |
| `createMapWidgetForParams(MapActivity, WidgetType, String, WidgetsPanel)` | Widget factory | Main | Return null for unrecognized types |

## Adding a New Plugin Checklist

1. Extend `OsmandPlugin` in `plugins/<featureName>/`
2. Register preferences in **constructor** (runs even when disabled — keep it lightweight)
3. Add `WidgetType` enum values **before** `createWidgets()` references them (global enum, not plugin-local)
4. Call `PluginsHelper.updateActionTypes()` for any `QuickActionType` registrations
5. Link settings screen via `getSettingsScreenType()` returning a `SettingsScreenType` value
6. For paid features: override `isPaid()` → `true` and `getOsmAndFeature()` → the relevant feature

## Preference Registration Pattern

```java
// In plugin constructor:
private OsmAndPreferenceBoolean MY_FEATURE_ENABLED = registerBooleanPreference("my_feature", false)
    .makeProfile()   // per-navigation-mode
    .makeShared()    // included in backup
    .cache();        // cache for hot reads
```

`makeProfile()` scopes to `ApplicationMode`; without it, the preference is global. `makeShared()` includes it in settings export. `cache()` only for preferences read every frame — invalidates only on mode switch.

## Widget Registration (Two-Step)

```java
// Step 1: createWidgets() — declares widget metadata
@Override
public void createWidgets(MapActivity mapActivity, List<MapWidgetInfo> widgets, ApplicationMode appMode) {
    WidgetInfoCreator creator = new WidgetInfoCreator(app, appMode);
    MapWidgetInfo info = creator.createWidgetInfo(WidgetType.MY_WIDGET);
    widgets.add(info);
}

// Step 2: createMapWidgetForParams() — factory
@Override
public MapWidget createMapWidgetForParams(MapActivity mapActivity, WidgetType widgetType, String customId, WidgetsPanel panel) {
    if (widgetType == WidgetType.MY_WIDGET) {
        return new MyWidget(mapActivity, customId, panel);
    }
    return null;
}
```

## Map Layer Z-Orders

Layers registered in `mapView.addLayer(layer, legacyZOrder, openGlZOrder)`:
- Legacy z-orders: 0.0 = background; 0.5–0.9 = data overlays; 1.0+ = UI chrome
- OpenGL z-orders are often negative (e.g., RouteLayer at -2.0)
- Always call `mapView.removeLayer(oldInstance)` before `addLayer()` — no deduplication
- Store layer references as plugin fields; look up before removal

## Context Menu Items

```java
// Return values are counter-intuitive:
// onRowItemClick returning false = KEEP menu open
// onContextMenuClick returning true = CLOSE menu
ContextMenuItem item = new ContextMenuItem("MY_ITEM")
    .setTitleId(R.string.my_feature, mapActivity)
    .setIcon(R.drawable.ic_my_icon)
    .setSelected(isEnabled) // shows toggle state
    .setColor(app, isEnabled ? R.color.osmand_orange : -1)
    .setListener((uiAdapter, view, it, isChecked) -> {
        // isChecked = new toggle state
        applyChange(isChecked);
        return true; // close menu
    });
```

## GPX Track Annotation

```java
@Override
public void attachAdditionalInfoToRecordedTrack(Location location, JSONObject json) {
    if (isEnabled() && hasSensorData()) {
        json.put("my_sensor_value", getCurrentValue());
    }
}
```

Note: `ExternalSensorsPlugin` and `VehicleMetricsPlugin` analysers are included in GPX analysis even when their plugins are disabled — special-cased in `PluginsHelper.getTrackPointsAnalyser()`.

## Gotchas

- `isEnableByDefault()` returning `true` auto-enables without user action — only `OsmandMonitoringPlugin` does this; never use for data-collecting or paid plugins
- `WidgetType` values must be registered globally before a plugin can use them — the enum is not plugin-local
- Kotlin plugins (astronomy, OBD) use `private val settings by lazy { ... }` for deferred settings init — `getSettingsPref()` registers a single opaque String preference that holds all settings as JSON
- Custom plugins (user-provided JSON configs) are stored as a JSON array in one SharedPreferences key — corrupt JSON silently skips those plugins at startup
- `isActive() = isEnabled() && !isLocked()` — `isLocked()` checks `needsInstallation()` for paid plugins; never use just `isEnabled()` for gating premium content
