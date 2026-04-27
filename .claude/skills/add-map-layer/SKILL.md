---
name: add-map-layer
description: "
  Add a new OsmandMapLayer subclass with correct dual-renderer (Canvas + OpenGL) boilerplate,
  density-aware resource caching, null-safe OpenGL access, and registration in MapLayers.
  Use when creating a new map overlay, adding a new rendering layer, or implementing a visual
  data layer on the map. Trigger phrases: "add a map layer", "new rendering layer", "create layer",
  "overlay on map". Do NOT use for HUD buttons or widgets (use add-widget-type), or for
  modifying existing layer rendering logic.
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/views/layers/base/OsmandMapLayer.java` — layer contract: onDraw, onPrepareBufferImage, drawInScreenPixels
- `OsmAnd/src/net/osmand/plus/views/MapLayers.java` — `createLayers()` with all existing z-orders
- `OsmAnd/src/net/osmand/plus/views/layers/GPXLayer.java` — example: async data loading, MapLayerData pattern
- `OsmAnd/src/net/osmand/plus/views/layers/POIMapLayer.java` — example: IContextMenuProvider implementation

Check z-order availability in `MapLayers.createLayers()` before choosing a value:
- `0.05–0.30` base tiles, `0.70–0.90` data overlays, `2.0–3.5` POI/points, `5.0–8.0` UI chrome

## Steps

### 1. Create the layer class

Create `OsmAnd/src/net/osmand/plus/views/layers/MyFeatureLayer.java`:

```java
public class MyFeatureLayer extends OsmandMapLayer {
    private static final Log LOG = PlatformUtil.getLog(MyFeatureLayer.class);

    private OsmandApplication app;
    private float density;
    private Paint paint;
    // For async data loading:
    private MapLayerData<List<MyObject>> data;

    public MyFeatureLayer(@NonNull Context context) {
        super(context);
    }

    @Override
    public void initLayer(@NonNull OsmandMapTileView view) {
        app = (OsmandApplication) view.getContext().getApplicationContext();
        density = view.getDensity();
        updateResources();
        initData(view);
    }

    private void initData(@NonNull OsmandMapTileView view) {
        data = new MapLayerData<List<MyObject>>(view) {
            @Override
            protected List<MyObject> calculateResult(
                    @NonNull QuadRect latLonBounds, int zoom) {
                // Runs on background thread — safe for blocking I/O
                return loadMyObjects(latLonBounds, zoom);
            }
        };
        // Trigger redraw when data arrives:
        data.setDataReadyCallback(box -> view.refreshMap());
    }

    private void updateResources() {
        // Recreate all bitmaps/paints at current density
        paint = new Paint();
        paint.setAntiAlias(true);
        // ... recreate bitmaps
    }

    @Override
    public void onPrepareBufferImage(Canvas canvas, RotatedTileBox tileBox,
            DrawSettings settings) {
        // Density change check — critical for Android Auto CarView
        float curDensity = view.isCarView() ? view.getCarViewDensity() : view.getDensity();
        if (density != curDensity) {
            density = curDensity;
            updateResources();
        }
        // Trigger async data load if viewport changed enough
        data.queryNewData(tileBox);
    }

    @Override
    public void onDraw(Canvas canvas, RotatedTileBox tileBox, DrawSettings settings) {
        List<MyObject> objects = data.getResults();
        if (objects == null || objects.isEmpty()) return;

        // settings.isNightMode() — use for color switching, NOT OsmandSettings
        boolean nightMode = settings.isNightMode();
        for (MyObject obj : objects) {
            float px = tileBox.getPixXFromLon(obj.getLon());
            float py = tileBox.getPixYFromLat(obj.getLat());
            canvas.drawCircle(px, py, 10 * density, paint);
        }
    }

    @Override
    public boolean drawInScreenPixels() {
        // true = canvas pre-rotated with map (geographic overlays)
        // false = canvas in screen space (UI controls, compasses)
        return false;
    }

    // OpenGL path (optional — only if supporting native renderer)
    @Override
    public void onUpdateFrame(MapRendererView renderer) {
        // null check is the caller's responsibility — but guard anyway:
        if (renderer == null) return;
        // Update GPU collections here
    }

    @Override
    public void destroyLayer() {
        data.clearCache();
        // Remove OpenGL listeners if registered:
        // MapRendererView renderer = getMapRenderer();
        // if (renderer != null) renderer.removeListener(this);
    }
}
```

### 2. Add a getter in MapLayers

Open `OsmAnd/src/net/osmand/plus/views/MapLayers.java` and add a field + getter:

```java
private MyFeatureLayer myFeatureLayer;

public MyFeatureLayer getMyFeatureLayer() { return myFeatureLayer; }
```

### 3. Register in MapLayers.createLayers()

In `MapLayers.createLayers()`, pick two z-orders (legacy Canvas + OpenGL). Check the existing list for conflicts:

```java
// (layer instance, legacy-canvas z-order, opengl z-order)
myFeatureLayer = new MyFeatureLayer(activity);
mapView.addLayer(myFeatureLayer, 2.7f, -1.5f);
```

### 4. Wire settings listener

Wire visibility toggle in `MapLayers.createLayers()` or `MapLayers.updateLayers()`, **not** inside `onDraw()`:

```java
settings.MY_FEATURE_ENABLED.addListener(enabled -> {
    app.runInUIThread(() -> {
        myFeatureLayer.setVisible(enabled);
        mapView.refreshMap();
    });
});
```

### 5. Implement IContextMenuProvider (optional)

If objects are selectable on long-press, implement `IContextMenuProvider` and register via `MapLayers.createLayers()` → `contextMenuLayer.setContextMenuProvider(myFeatureLayer)`.

## Common Mistakes

1. **Missing OpenGL null guard**: `getMapRenderer()` returns null during startup and in Canvas mode. Never call `getMapRenderer().requestRender()` — always null-check first. NPE only reproduces during renderer mode toggle.

2. **addLayer() missing second z-order argument**: `mapView.addLayer(layer, 2.7f)` silently places the layer at wrong depth in the OpenGL pipeline. Always pass both z-orders: `addLayer(layer, 2.7f, -1.5f)`.

3. **Layer removal during draw cycle**: Calling `removeLayer()` from inside `onDraw()` causes inconsistent state. Only add/remove layers from the main thread outside the draw loop (activity startup or via a posted Runnable).

4. **Android Auto density**: `resources.getDisplayMetrics().density` returns phone density even in car mode. Use `view.isCarView() ? view.getCarViewDensity() : view.getDensity()` in `onPrepareBufferImage()`.

5. **Stale viewport during animation**: `tileBox` is a per-frame snapshot. Never cache it between frames — always use the one passed to `onDraw()`.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: enable the feature that shows the layer and verify it renders without NPE in logcat. Toggle between Canvas and OpenGL renderer in Settings → Troubleshooting to verify both pipelines.
