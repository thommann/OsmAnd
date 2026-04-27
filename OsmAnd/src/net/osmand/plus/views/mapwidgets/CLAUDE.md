# OsmAnd Widget System — `net.osmand.plus.views.mapwidgets`

155+ configurable widgets displayed across four panels (left, right, top, bottom). Full infrastructure for widget definitions, state, configuration UI, ordering, visibility, and per-profile persistence.

## Architecture Tiers

1. **`WidgetType` enum** — global registry; every widget type is a value here
2. **`MapWidgetsFactory`** — one giant `switch(widgetType)` that instantiates concrete widgets
3. **`WidgetsInitializer`** — calls factory + `WidgetInfoCreator` at startup to create all `MapWidgetInfo` objects
4. **`MapWidgetRegistry`** — owns all live instances; notifies listeners on change
5. **`MapWidgetInfo` hierarchy** — bridges widgets to settings (`SideWidgetInfo`, `CenterWidgetInfo`, `SimpleWidgetInfo`, `ComplexWidgetInfo`)
6. **`configure/`** — user-facing configuration UI

## Adding a New Widget

1. Add a `WidgetType` enum value (global — not plugin-local)
2. Create `MyWidget extends SimpleWidget` (or `TextInfoWidget`, `MapWidget`)
3. Create `MyWidgetState extends SimpleWidgetState` (if stateful)
4. Add a `case MY_WIDGET_TYPE:` branch in `MapWidgetsFactory.createWidget()`
5. Register in the plugin's `createWidgets()` + `createMapWidgetForParams()`

**Widget initialization is static** — plugins registered post-startup require an app restart.

## State-Before-Widget Pattern

Widget state is always created before the widget and passed in:
```java
MyWidgetState state = new MyWidgetState(app, customId);
return new MyWidget(mapActivity, state, customId, panel);
// NEVER create state inside widget constructor
```

State owns the profile-aware preferences. Widget owns the view.

## Profile-Aware Preferences

All widget preferences use compound keys and `.makeProfile()`:
```java
// In WidgetState constructor:
String prefId = WIDGET_SIZE_PREFIX + widgetType.id + (customId != null ? customId : "");
sizePref = settings.registerEnumStringPreference(prefId, WidgetSize.MEDIUM, WidgetSize.values(), WidgetSize.class)
    .makeProfile();
```

Preference keys are built by string concatenation — **never rename a `WidgetType.id` string** after shipping. Add migration entries in `WidgetsIdsMapper` if a rename is unavoidable.

## Custom Widget IDs

Duplicate widgets get IDs: `widgetTypeId + "__" + System.currentTimeMillis()`. The `"__"` delimiter detects custom widgets: `key.contains(DELIMITER)`. All preference keys for that instance append the `customId` suffix.

Two duplicates created within the same millisecond share IDs and preferences — rare but possible.

## Capability Marker Interfaces

```java
class MyWidget extends SimpleWidget implements ISupportWidgetResizing, ISupportSidePanel {
    // ISupportWidgetResizing = can resize (SMALL/MEDIUM/LARGE)
    // ISupportMultiRow      = can appear in multi-row vertical panel
    // IComplexWidget        = needs view recreation on panel change
    // ISupportSidePanel     = LEFT/RIGHT panels only
    // ISupportVerticalPanel = TOP/BOTTOM panels only
}
```

`WidgetInfoCreator` and `WidgetsContextMenu` both inspect these via `instanceof` at runtime.

## Paged Ordering Encoding

Widget ordering serialized as one preference string: `"widgetA,widgetB;widgetC,widgetD"` where `;` separates pages and `,` separates widgets within a page. `WidgetsPanel` parses this to compute `(pageIndex, orderWithinPage)`. `DEFAULT_ORDER = 1000` means not yet placed — it does NOT mean hidden.

## Visibility String Protocol

Three states encoded as key prefixes in per-profile visibility strings:
- No prefix = visible
- `+` prefix = collapsed/visible
- `-` prefix = hidden

`MapWidgetInfo.isEnabledForAppMode()` checks `contains(key)`, `contains("+"+key)`, `contains("-"+key)`. To hide a widget: write the `-` prefix key. `DEFAULT_ORDER` alone does not suppress rendering.

## Filter Modes (Bitflags)

```java
// Compose filters with OR:
int filter = AVAILABLE_MODE | ENABLED_MODE | MATCHING_PANELS_MODE;
List<MapWidgetInfo> widgets = registry.getFilteredWidgets(appMode, filter, panel);
```

## Widget Update Performance

`updateInfo()` and `updateSimpleWidgetInfo()` run every map frame on the UI thread. Use threshold-based invalidation:
```java
if (Math.abs(newSpeed - cachedSpeed) > SPEED_THRESHOLD) {
    cachedSpeed = newSpeed;
    setText(formatSpeed(newSpeed));
}
// Do NOT call setText() unconditionally every frame
```

## RTL Support

`WidgetsPanel.getRtlPanel()` swaps LEFT ↔ RIGHT. TOP and BOTTOM are unaffected. Widget internal layouts must use `start`/`end` instead of `left`/`right` in XML.

## `copyPrefs()` Must Chain to `super`

Missing `super.copyPrefs()` in any `WidgetState` subclass silently drops parent-class preference values when copying an `ApplicationMode`:
```java
@Override
public void copyPrefs(ApplicationMode appMode, String customId) {
    super.copyPrefs(appMode, customId); // REQUIRED
    // ... copy child prefs
}
```

## Gotchas

- `updateInfo()` / `updateSimpleWidgetInfo()` must be cheap — no I/O, no heavy computation without caching
- RTL only swaps panel sides — widget-internal RTL requires XML `start`/`end` attributes
- `DEFAULT_ORDER = 1000` does not hide a widget — write `-prefKey` to the visibility string to hide
- Custom IDs use millisecond timestamp suffix — two duplicates created <1ms apart share IDs
- `copyPrefs()` must call `super` — missing super call drops parent state on mode copy
