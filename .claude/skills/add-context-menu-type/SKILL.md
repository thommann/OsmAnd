---
name: add-context-menu-type
description: "
  Add a new object type to the long-press context menu system: a MenuController subclass,
  MenuBuilder subclass, factory dispatch in MenuController.getMenuController(), and action
  button wiring. Use when adding context menu support for a new map object type, implementing
  long-press behavior for a new entity, or creating new context menu entries for a custom
  layer. Trigger phrases: "add context menu", "new context menu type", "long press menu",
  "context menu controller". Do NOT use for route preparation cards (use add-route-card),
  or for the track details panel (use TrackMenuFragment card pattern).
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/mapcontextmenu/MenuController.java` — type-dispatch factory, all controller hooks
- `OsmAnd/src/net/osmand/plus/mapcontextmenu/MenuBuilder.java` — template method `build()`, plugin rows
- `OsmAnd/src/net/osmand/plus/mapcontextmenu/MapContextMenu.java` — `show()` entry point
- `OsmAnd/src/net/osmand/plus/mapcontextmenu/controllers/AmenityMenuController.java` — real example
- `OsmAnd/src/net/osmand/plus/mapcontextmenu/builders/AmenityMenuBuilder.java` — real example

## Steps

### 1. Create the MenuController subclass

Create `OsmAnd/src/net/osmand/plus/mapcontextmenu/controllers/MyTypeMenuController.java`:

```java
public class MyTypeMenuController extends MenuController {
    private MyObject myObject;

    public MyTypeMenuController(@NonNull OsmandApplication app,
            @NonNull MapActivity mapActivity, @NonNull PointDescription pointDescription,
            @NonNull MyObject object) {
        super(new MyTypeMenuBuilder(app, mapActivity, pointDescription, object),
              pointDescription, mapActivity);
        this.myObject = object;
        builder.setShowNearestWiki(true); // optional
    }

    @Override
    protected void setObject(Object object) {
        if (object instanceof MyObject) myObject = (MyObject) object;
    }

    @Override
    protected Object getObject() { return myObject; }

    // Main action button (blue button at top):
    @Override
    @Nullable
    public ButtonController getMainButtonController() {
        return new ButtonController() {
            @Override public int getTitleRes() { return R.string.my_action; }
            @Override public void buttonPressed() {
                // Perform main action
                contextMenu.close();
            }
        };
    }

    // hasBackAction() = true enables back-navigation in menu history stack
    @Override
    public boolean hasBackAction() { return false; }
}
```

### 2. Create the MenuBuilder subclass

Create `OsmAnd/src/net/osmand/plus/mapcontextmenu/builders/MyTypeMenuBuilder.java`:

```java
public class MyTypeMenuBuilder extends MenuBuilder {
    private MyObject myObject;

    public MyTypeMenuBuilder(@NonNull OsmandApplication app,
            @NonNull MapActivity mapActivity,
            @NonNull PointDescription pointDescription,
            @NonNull MyObject object) {
        super(mapActivity);
        this.myObject = object;
    }

    @Override
    public void build(@NonNull View view, @NonNull Object object) {
        super.build(view, object); // REQUIRED — super adds plugin rows and shared header setup
        // Add domain-specific rows below
        buildRow(view, R.drawable.ic_action_info, null,
            getString(R.string.my_label) + ": " + myObject.getValue(),
            0, false, null, false, 1, false, null, false);
    }
}
```

### 3. Register in MenuController.getMenuController() factory

Open `OsmAnd/src/net/osmand/plus/mapcontextmenu/MenuController.java`, find `getMenuController()`, add an `instanceof` branch:

```java
} else if (object instanceof MyObject) {
    menuController = new MyTypeMenuController(app, mapActivity, pointDescription,
        (MyObject) object);
}
```

### 4. Show the menu from your layer

From a touch handler in your map layer:
```java
// In your layer's onLongPressEvent or onTouchEvent:
LatLon latLon = tileBox.getLatLonFromPixel(px, py);
PointDescription description = new PointDescription(
    PointDescription.POINT_TYPE_MY_TYPE, myObject.getName());
mapActivity.getContextMenu().show(latLon, description, myObject);
```

## Common Mistakes

1. **Missing super.build()**: In `MenuBuilder` subclasses, omitting `super.build(view, object)` drops plugin rows and shared header setup — the menu renders with missing elements.

2. **Return value confusion**: `onContextMenuClick` returning `true` closes the menu; `false` keeps it open. `onRowItemClick` returning `false` keeps the menu open. These are counter-intuitive.

3. **Controller re-acquisition on mode change**: `MenuController` is re-acquired (not reused) when the app mode changes or when `update=true` is passed — avoid heavy initialization in the constructor.

4. **findMenuFragment() null dereference**: `findMenuFragment()` returns a `WeakReference` that can be null at any time. Every deref must be null-checked.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: long-press on a map object of the new type. The context menu should appear with correct title, icon, and action buttons.
