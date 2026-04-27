---
name: add-osmand-plugin
description: "
  Scaffold a new OsmandPlugin subclass with all required extension points wired up.
  Use when adding a new optional feature, creating a plugin from scratch, or implementing
  a plugin that adds map layers, widgets, or settings. Trigger phrases: "add a plugin",
  "create a new plugin", "new plugin for X feature", "implement plugin". Do NOT use for
  adding code to an existing plugin class, or for core non-plugin subsystems like RoutingHelper
  or ResourceManager.
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/plugins/OsmandPlugin.java` — base class and all 50+ lifecycle hooks
- `OsmAnd/src/net/osmand/plus/plugins/PluginsHelper.java` — `initPlugins()` registration list
- `OsmAnd/src/net/osmand/plus/plugins/astronomy/AstronomyPlugin.kt` — Kotlin plugin example with lazy settings
- `OsmAnd/src/net/osmand/plus/plugins/weather/WeatherPlugin.java` — Java plugin with layers, widgets, quick actions

Decide Java vs Kotlin: astronomy and OBD use Kotlin; most legacy plugins are Java.

## Steps

### 1. Create the plugin class

Create `OsmAnd/src/net/osmand/plus/plugins/<featureName>/<FeatureName>Plugin.java`:

```java
public class MyFeaturePlugin extends OsmandPlugin {
    private static final String ID = "net.osmand.plus.myfeature";
    private static final Log LOG = PlatformUtil.getLog(MyFeaturePlugin.class);

    // Declare ALL preferences in constructor — runs even when plugin is disabled
    public final CommonPreference<Boolean> MY_SETTING;
    private MyFeatureLayer myLayer; // store for remove-before-add pattern

    public MyFeaturePlugin(OsmandApplication app) {
        super(app);
        // .makeProfile() = per ApplicationMode; .makeGlobal() = shared across modes
        MY_SETTING = registerBooleanPreference("my_feature_enabled", false)
            .makeProfile().makeShared().cache();
    }

    @Override public String getId() { return ID; }
    @Override public String getName() { return app.getString(R.string.my_feature_name); }
    @Override public String getDescription(boolean linksEnabled) {
        return app.getString(R.string.my_feature_description);
    }

    @Override
    public void init(@Nullable OsmandApplication app, @Nullable MapActivity activity) {
        // CRITICAL: activity is null at app startup — never touch MapActivity here
        if (app == null) return;
        // Initialize non-UI subsystems only
    }

    @Override
    public void mapActivityCreate(@NonNull MapActivity activity) {
        // First place safe to access Activity after startup
    }

    @Override
    public void mapActivityResume(@NonNull MapActivity activity) {
        // Register sensors/broadcast receivers
    }

    @Override
    public void mapActivityPause(@NonNull MapActivity activity) {
        // Unregister sensors/broadcast receivers (symmetric with resume)
    }

    @Override
    public void registerLayers(@NonNull Context context, @Nullable MapActivity activity) {
        OsmandMapTileView mapView = app.getOsmandMap().getMapView();
        // Always remove before add — no deduplication built in
        if (myLayer != null) mapView.removeLayer(myLayer);
        myLayer = new MyFeatureLayer(app);
        // Choose z-order: 0.7-0.9=data overlays, 2-3=POI, 5-8=UI chrome
        // Check MapLayers.createLayers() for taken z-values first
        mapView.addLayer(myLayer, 2.7f);
    }
}
```

### 2. Register in PluginsHelper

Open `OsmAnd/src/net/osmand/plus/plugins/PluginsHelper.java`, find `initPlugins(OsmandApplication app)`, add:

```java
plugins.add(new MyFeaturePlugin(app));
```

Order is irrelevant unless your constructor reads another plugin's preferences.

### 3. Add WidgetType entries (only if plugin has widgets)

Open `OsmAnd/src/net/osmand/plus/views/mapwidgets/WidgetType.java` and add the enum value. The `WidgetType` enum is **global** — not plugin-local. Must exist before `createWidgets()` is called:

```java
MY_FEATURE_WIDGET(R.string.my_widget_title, R.string.my_widget_desc,
    R.drawable.ic_my_widget, R.drawable.ic_my_widget_night, WidgetsPanel.RIGHT),
```

Then in the plugin:
```java
@Override
public void createWidgets(@NonNull MapActivity activity,
        @NonNull List<MapWidgetInfo> widgets, @NonNull ApplicationMode appMode) {
    WidgetInfoCreator creator = new WidgetInfoCreator(app, appMode);
    widgets.add(creator.createWidgetInfo(WidgetType.MY_FEATURE_WIDGET));
}

@Override
public MapWidget createMapWidgetForParams(@NonNull MapActivity activity,
        @NonNull WidgetType widgetType, @Nullable String customId,
        @Nullable WidgetsPanel panel) {
    if (widgetType == WidgetType.MY_FEATURE_WIDGET) {
        return new MyFeatureWidget(activity, customId, panel);
    }
    return null;
}
```

### 4. Add quick actions (optional)

Create action class in `quickaction/actions/`, then register the `QuickActionType` in the plugin:
```java
@Override
public List<QuickActionType> getQuickActionTypes() {
    return Collections.singletonList(MyFeatureAction.TYPE);
}
```

### 5. Gate paid features

If paid: override `isPaid()` → `true`, `getOsmAndFeature()` → the relevant enum value. Always check `isActive()` (= `isEnabled() && !isLocked()`) for premium gating, never just `isEnabled()`.

### 6. Add new strings

Add to the **top** of `OsmAnd/res/values/strings.xml` — not the bottom, not the middle. Weblate ingests from the top.

## Common Mistakes

1. **MapActivity in init()**: `init()` receives `activity=null` at startup. Only `mapActivityCreate()` has a real Activity. Calling `activity.getSupportFragmentManager()` in `init()` causes NPE.

2. **Heavy constructor work**: Constructor runs for ALL plugins at cold start, including disabled ones. Avoid I/O, network, bitmaps in constructors — only `registerXxxPreference()` calls.

3. **Duplicate layers on toggle**: Always `removeLayer(myLayer)` before `addLayer()` in `registerLayers()`. Without this, toggling the plugin accumulates duplicate layer instances.

4. **WeakReference listener GC**: `registerBooleanPreference().addListener(val -> updateUI())` — the lambda is collected immediately. Store the listener as `private final StateChangedListener<Boolean> myListener = val -> updateUI();` instance field.

5. **Widget initialization is static**: `PluginsHelper.createMapWidgets()` runs once at startup. A plugin installed post-startup requires app restart before its widgets appear.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: Settings → Plugins → new plugin should appear in list. Enable it and verify `mapActivityCreate()` is reached (add a log line during development).
