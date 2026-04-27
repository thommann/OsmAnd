---
name: add-quick-action
description: "
  Scaffold a new QuickAction implementation with static TYPE constant, QuickActionIds entry,
  MapButtonsHelper registration, and optional drawUI/fillParams layout. Use when creating
  a new quick action button, adding a toolbar shortcut, or implementing a new configurable
  map action. Trigger phrases: "add a quick action", "new quick action", "create action button",
  "toolbar action". Do NOT use for fixed HUD buttons like compass or zoom (those extend MapButton
  and are registered in MapHudLayout, not MapButtonsHelper).
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/quickaction/QuickAction.java` — base class, TYPE pattern, execute/drawUI/fillParams triad
- `OsmAnd/src/net/osmand/plus/quickaction/QuickActionIds.java` — all integer IDs
- `OsmAnd/src/net/osmand/plus/quickaction/MapButtonsHelper.java` — `updateActionTypes()` registration
- `OsmAnd/src/net/osmand/plus/quickaction/SwitchableAction.java` — for ordered multi-item toggles
- An existing similar action, e.g. `actions/ShowHidePoiFavoritesAction.java`

## Steps

### 1. Add the integer ID in QuickActionIds

Open `OsmAnd/src/net/osmand/plus/quickaction/QuickActionIds.java`. Add a new constant **after all existing ones** with the next sequential value:

```java
public static final int MY_ACTION_ID = 47; // use next available integer
```

The integer ID is persisted in user data. Never reuse a retired ID.

### 2. Create the action class

Create `OsmAnd/src/net/osmand/plus/quickaction/actions/MyAction.java`:

```java
public class MyAction extends QuickAction {
    public static final QuickActionType TYPE = new QuickActionType(
        QuickActionIds.MY_ACTION_ID,
        "my_action",           // string ID — persisted in user JSON, never change
        MyAction.class
    ).nameRes(R.string.my_action_name)
     .iconRes(R.drawable.ic_action_my_icon)
     .category(QuickActionType.CONFIGURE_MAP) // or CREATE_CATEGORY, NAVIGATION, etc.
     .nonEditable();           // omit this line if the action has configurable params

    // Required constructors:
    public MyAction() { super(TYPE); }
    public MyAction(QuickAction quickAction) { super(quickAction); }

    @Override
    public void execute(@NonNull MapActivity mapActivity) {
        OsmandApplication app = mapActivity.getMyApplication();
        // Perform the action
        boolean newState = !app.getSettings().MY_SETTING.get();
        app.getSettings().MY_SETTING.set(newState);
        mapActivity.refreshMapComplete();
    }

    // Only needed if the action is editable (has configurable params):
    @Override
    public void drawUI(@NonNull ViewGroup parent, @NonNull MapActivity mapActivity) {
        View view = LayoutInflater.from(mapActivity)
            .inflate(R.layout.quick_action_my_action, parent, false);
        parent.addView(view);
        // Populate UI from getParams().get(KEY_MY_PARAM)
    }

    @Override
    public boolean fillParams(@NonNull View root, @NonNull MapActivity mapActivity) {
        // Read from the SAME view instance returned by drawUI()
        // Store into getParams().put(KEY_MY_PARAM, value)
        return true; // false = validation error, keep dialog open
    }
}
```

For a toggle between multiple items (e.g., cycling through map styles), extend `SwitchableAction` instead.

### 3. Register in MapButtonsHelper

Open `OsmAnd/src/net/osmand/plus/quickaction/MapButtonsHelper.java`, find `updateActionTypes()`, add:

```java
ActionType.REGISTERED_ACTIONS.add(MyAction.TYPE);
```

Also add the TYPE to the plugin's `getQuickActionTypes()` if the action belongs to a plugin:
```java
@Override
public List<QuickActionType> getQuickActionTypes() {
    return Collections.singletonList(MyAction.TYPE);
}
```

### 4. Create layout XML (only for editable actions)

Create `OsmAnd/res/layout/quick_action_my_action.xml`. Model it on `quick_action_show_hide_pois.xml` — typically a LinearLayout with labels and controls matching the `KEY_*` constants.

## Common Mistakes

1. **String ID change after shipping**: The QuickActionType string ID (`"my_action"`) is stored in user JSON configurations. Changing it silently breaks all existing user quick-action setups.

2. **fillParams() on wrong View**: `fillParams()` must operate on the exact `View` instance that `drawUI()` inflated. They share implicit view references — creating a fresh inflation in `fillParams()` returns stale/empty values.

3. **nonEditable() vs editable**: If `nonEditable()` is set, `drawUI()` / `fillParams()` are never called. If you forget `nonEditable()` on a simple action, users get an empty configuration dialog.

4. **QuickActionsWidget double NewAction**: `QuickActionsWidget` internally appends a `NewAction` placeholder. Never add `NewAction` to the list you pass to the widget — it appears twice.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: Configure screen → Quick actions → Add action — the new action should appear in the list under its category.
