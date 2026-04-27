---
name: add-widget-type
description: "
  Add a new map widget type end-to-end across all five required touch points: WidgetType enum
  entry, MapWidgetsFactory switch case, concrete widget class, optional WidgetState subclass,
  and layout XML. Use when creating a new widget, adding a dashboard metric display, or
  implementing a new map info panel. Trigger phrases: "add a widget", "new widget type",
  "create widget", "add map widget". Do NOT use for HUD buttons like compass or my-location
  (those extend MapButton), or for modifying an existing widget's displayed value.
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/views/mapwidgets/WidgetType.java` — global enum, all widget metadata
- `OsmAnd/src/net/osmand/plus/views/mapwidgets/MapWidgetsFactory.java` — one `switch` that instantiates all widgets
- `OsmAnd/src/net/osmand/plus/views/mapwidgets/widgets/SimpleWidget.java` — base for text+icon widgets
- `OsmAnd/src/net/osmand/plus/views/mapwidgets/widgetstates/SimpleWidgetState.java` — profile-aware state
- `OsmAnd/src/net/osmand/plus/views/mapwidgets/widgets/CurrentSpeedWidget.java` — minimal real example

## Steps

### 1. Add WidgetType enum value

Open `OsmAnd/src/net/osmand/plus/views/mapwidgets/WidgetType.java`. Add at the end of the enum (before the semicolon), providing all required metadata:

```java
MY_NEW_WIDGET(
    R.string.my_widget_title,           // displayed name
    R.string.my_widget_description,     // settings description
    R.drawable.ic_my_widget_day,        // day icon
    R.drawable.ic_my_widget_night,      // night icon
    WidgetsPanel.RIGHT,                 // default panel
    new WidgetsGroup("mywidget_group")   // group (reuse existing if applicable)
),
```

NEVER rename the string literal ID after shipping — it's persisted in user preferences.

### 2. Create the widget state (only if widget is configurable)

Create `OsmAnd/src/net/osmand/plus/views/mapwidgets/widgetstates/MyWidgetState.java`:

```java
public class MyWidgetState extends SimpleWidgetState {
    // All pref keys use customId suffix for duplicate-widget isolation
    private final CommonPreference<MyEnum> modePref;

    public MyWidgetState(@NonNull OsmandApplication app, @Nullable String customId) {
        super(app, customId, WidgetType.MY_NEW_WIDGET);
        // Key = prefix + widgetType.id + customId. NEVER change widgetType.id after shipping.
        String prefId = "my_widget_mode" + (customId != null ? customId : "");
        modePref = settings.registerEnumStringPreference(prefId,
            MyEnum.DEFAULT, MyEnum.values(), MyEnum.class).makeProfile();
    }

    @Override
    public void copyPrefs(@NonNull ApplicationMode appMode, @Nullable String customId) {
        super.copyPrefs(appMode, customId); // REQUIRED — missing super drops parent state
        registerPreferenceCopy(modePref, appMode, customId);
    }
}
```

### 3. Create the widget class

Create `OsmAnd/src/net/osmand/plus/views/mapwidgets/widgets/MyNewWidget.java`:

```java
public class MyNewWidget extends SimpleWidget {
    private static final float VALUE_THRESHOLD = 0.5f; // update only on meaningful change
    private float cachedValue = Float.NaN;
    private MyWidgetState widgetState;

    public MyNewWidget(@NonNull MapActivity mapActivity,
            @NonNull MyWidgetState widgetState,
            @Nullable String customId, @Nullable WidgetsPanel panel) {
        super(mapActivity, WidgetType.MY_NEW_WIDGET, customId, panel);
        this.widgetState = widgetState;
        updateInfo(null); // initial value
    }

    @Override
    protected void updateSimpleWidgetInfo(@Nullable DrawSettings drawSettings) {
        // Called EVERY MAP FRAME on the UI thread — must be cheap
        float newValue = computeCurrentValue();
        if (Math.abs(newValue - cachedValue) < VALUE_THRESHOLD) return; // threshold guard
        cachedValue = newValue;
        if (Float.isNaN(newValue)) {
            setText(NO_VALUE, null);
        } else {
            setText(OsmAndFormatter.getFormattedValue(newValue, getMyUnit()), getMyUnit());
        }
        setImageDrawable(getMyIcon(drawSettings));
    }
}
```

### 4. Add factory case in MapWidgetsFactory

Open `OsmAnd/src/net/osmand/plus/views/mapwidgets/MapWidgetsFactory.java`, find the giant `switch(widgetType)` in `createMapWidget()`, add:

```java
case MY_NEW_WIDGET: {
    MyWidgetState state = new MyWidgetState(app, customId);
    return new MyNewWidget(mapActivity, state, customId, panel);
}
```

**State-before-widget pattern**: always construct state first, pass it to the widget. Never create state inside the widget constructor.

### 5. Register in plugin's createWidgets() and createMapWidgetForParams()

See `add-osmand-plugin` for how to declare and factory-create widgets from a plugin.

### 6. Create layout XML (if custom layout needed)

Create `OsmAnd/res/layout/widget_my_new.xml`. Check `widget_simple_item.xml` for the standard layout pattern. For resizable widgets, create `_small`, `_medium`, `_large` variants.

### 7. Add widget to WidgetsInitializer group

Open `OsmAnd/src/net/osmand/plus/views/mapwidgets/WidgetsInitializer.java` and add the type to the appropriate group list.

## Common Mistakes

1. **updateSimpleWidgetInfo() is expensive**: This runs every map frame on the UI thread. Any string formatting, unit conversion, or route calculation without a cache causes frame drops. Use a threshold check and cached value.

2. **Missing super.copyPrefs()**: In `MyWidgetState.copyPrefs()`, forgetting `super.copyPrefs(appMode, customId)` silently drops parent-class preference values when copying an ApplicationMode.

3. **Renaming WidgetType.id string**: The `id` string is persisted in user preferences. Renaming it orphans all user widget configurations. Add a migration entry in `WidgetsIdsMapper` if renaming is unavoidable.

4. **Widget init is static**: `PluginsHelper.createMapWidgets()` runs once. A plugin enabled after app startup won't show its widgets until restart.

5. **DEFAULT_ORDER is not hidden**: `DEFAULT_ORDER = 1000` means no configured position, NOT hidden. To hide a widget, write the `-prefKey` visibility prefix — not just omitting it from ordering.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: Configure map → Widgets → the new widget type should appear. Add it to a panel and verify `updateSimpleWidgetInfo()` is called (check with a log statement).
