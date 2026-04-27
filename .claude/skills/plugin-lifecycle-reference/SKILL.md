---
name: plugin-lifecycle-reference
description: "
  Reference guide for OsmAnd plugin lifecycle hooks, their calling thread, when activity
  is available, and threading constraints. Use when implementing a new plugin hook,
  understanding plugin initialization order, debugging plugin lifecycle issues, or checking
  when it is safe to access MapActivity from a plugin. Trigger phrases: plugin lifecycle,
  plugin hooks, when is init called, plugin threading, mapActivityCreate vs init.
  Do NOT use as a scaffold for creating a new plugin (use add-osmand-plugin for that).
---

## Key source files

- `OsmAnd/src/net/osmand/plus/plugins/OsmandPlugin.java` — base class for all plugins; defines all lifecycle hook signatures and default no-op implementations
- `OsmAnd/src/net/osmand/plus/plugins/PluginsHelper.java` — `initPlugin()` (startup, activity=null), `enablePlugin()` (user action, activity non-null), plugin registry
- `OsmAnd/src/net/osmand/plus/activities/MapActivity.java` — calls `mapActivityCreate/Resume/Pause/Destroy()` on all enabled plugins
- `OsmAnd/src/net/osmand/plus/views/MapLayers.java` — `createLayers()` calls `registerLayers()` on all enabled plugins; z-order registration

## Plugin Lifecycle Hooks Reference

| Method | Activity available? | Thread | When called |
|--------|--------------------|---------|-----------|
| `Constructor` | Never (null) | Main | App startup — ALL plugins, even disabled |
| `init(app, activity)` | null at startup; non-null when manually enabled | Main | Plugin enabled; activity=null at startup |
| `disable(app)` | — | Main | Plugin disabled by user |
| `mapActivityCreate(activity)` | Yes | Main | Every `MapActivity.onCreate()` |
| `mapActivityResume(activity)` | Yes | Main | `MapActivity.onResume()` |
| `mapActivityPause(activity)` | Yes | Main | `MapActivity.onPause()` |
| `mapActivityDestroy(activity)` | Yes | Main | `MapActivity.onDestroy()` |
| `registerLayers(context, activity)` | Nullable | Main | Layer creation phase during startup |
| `createWidgets(activity, widgets, mode)` | Yes | Main | Widget initialization |
| `createMapWidgetForParams(...)` | Yes | Main | Widget factory — return null for unrecognized types |
| `mapActivityKeyUp(activity, keyCode)` | Yes | Main | Hardware key press |
| `contextMenuFragment(menu, ...)` | Yes | Main | Context menu item injection |
| `optionsMenuFragment(activity, ...)` | Yes | Main | Options menu item injection |

## The `init()` Null Activity Contract

`init()` is called twice:
1. **At app startup**: `PluginsHelper.initPlugin(app, null)` — `activity` is `null`
2. **When user enables plugin**: `PluginsHelper.enablePlugin(activity, plugin)` — `activity` is non-null

```java
@Override
public void init(@Nullable OsmandApplication app, @Nullable MapActivity activity) {
    if (app == null) return;
    // Safe: any non-UI work
    initMySubsystem(app);
    if (activity == null) return; // startup path — don't touch Activity
    // Only reached when user manually enables the plugin:
    showWelcomeDialog(activity);
}
```

## What runs for disabled plugins

The **constructor always runs** — even for disabled plugins at cold start:
- Preference registration happens in constructor — OK
- Service connections, bitmaps, network requests — NOT OK, slows cold start

`init()`, `mapActivityCreate()`, and all other hooks are **only called for enabled plugins**.

## Preference registration timing

Preferences MUST be registered in the **constructor**. They must exist before any code tries to read them:

```java
// CORRECT — in constructor:
MY_PREF = registerBooleanPreference("my_pref", false).makeProfile();

// WRONG — in init() — may fail if any code reads MY_PREF before init() is called:
@Override public void init(...) {
    MY_PREF = ...; // too late
}
```

Kotlin plugins (astronomy, OBD) use `private val settings by lazy { ... }` for deferred settings init — acceptable because the lazy accessor handles the timing.

## Layer z-order registry

Layers registered in `MapLayers.createLayers()` with two z-values:

```java
mapView.addLayer(myLayer, legacyZ, openGlZ);
//                         ↑          ↑
//                    canvas path   OpenGL path
// Both required — omitting openGlZ silently uses wrong depth in OpenGL mode
```

OpenGL z-orders are often negative (e.g., RouteLayer at -2.0). Touch events dispatch in **reverse** z-order (highest z first).

## isActive() vs isEnabled()

```java
// isEnabled(): user has enabled the plugin
// isLocked(): plugin needs purchase (needsInstallation() for paid plugins)
// isActive() = isEnabled() && !isLocked()

// For premium feature gating, ALWAYS check isActive():
if (!getPlugin(MyPlugin.class).isActive()) {
    ChoosePlanFragment.showInstance(activity, OsmAndFeature.MY_FEATURE);
    return;
}
```

## Kotlin lazy settings pattern

Kotlin plugins use deferred settings initialization via a lazy companion:

```kotlin
class MyPlugin(app: OsmandApplication) : OsmandPlugin(app) {
    private val pluginSettings: MyPluginSettings by lazy {
        MyPluginSettings(app) // registers all prefs lazily
    }

    // getSettingsPref() registers one opaque JSON string preference
    // that holds all settings serialized as JSON — not individual preferences
}
```

This differs from Java plugins where preferences are individual `CommonPreference<T>` fields on the plugin.
