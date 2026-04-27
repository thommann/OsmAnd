# OsmAnd Map Rendering Views — `net.osmand.plus.views`

Core map rendering engine. `OsmandMapTileView` owns the viewport, layer collections, gesture detection, and animation threading. Dual rendering backends: legacy Android Canvas and native OpenGL (`AtlasMapRendererView` via JNI).

## Key Classes

| Class | Role |
|-------|------|
| `OsmandMapTileView` | Central hub: viewport (`RotatedTileBox`), layer list, gesture dispatch, frame rate control |
| `MapLayers` | Registry + factory for all 23 layers in strict z-order |
| `AnimateDraggingMapThread` | Daemon thread for pan/zoom/rotate interpolation; posts via `baseHandler` |
| `OsmandMap` | High-level facade over `OsmandMapTileView` |
| `MapViewWithLayers` | Android View lifecycle wrapper |

## Layer Contract

Every `OsmandMapLayer` subclass implements:

```java
// Called first — recompute cached data / GPU collections
void onPrepareBufferImage(Canvas canvas, RotatedTileBox tileBox, DrawSettings settings)

// Actual canvas drawing (no-op if OpenGL pipeline is active for this layer)
void onDraw(Canvas canvas, RotatedTileBox tileBox, DrawSettings settings)

// true = canvas pre-rotated with map (geographic overlays)
// false = canvas is screen-space (UI controls)
boolean drawInScreenPixels()
```

`DrawSettings` carries `nightMode`, `updateVectorRendering`, and `density` — always read these from `DrawSettings`, never query `OsmandSettings` inside `onDraw()`.

## Dual Pipeline Rules

**OpenGL null guard — always:**
```java
MapRendererView renderer = getMapRenderer();
if (renderer != null) {
    renderer.requestRender();
}
// Never: getMapRenderer().requestRender() — NPE during startup and canvas mode
```

`hasMapRenderer()` / `isMapRendererAvailable()` check if OpenGL is active. Many layers support both pipelines — Canvas as fallback when `getMapRenderer() == null`.

## Z-Order Registration

```java
// In MapLayers.createLayers():
mapView.addLayer(myLayer, 2.5f, -0.5f); // (layer, legacyZ, openGlZ)
```

Lookup existing values in `MapLayers.createLayers()` before choosing z-values. OpenGL z-orders are often negative. Touch events dispatch in **reverse** z-order (highest first) — a layer at z=8 gets taps before z=2.

## Density-Aware Resource Caching

In `onPrepareBufferImage`, check density including CarView (Android Auto):
```java
float curDensity = mapView.isCarView() ? mapView.getCarViewDensity() : this.density;
if (this.density != curDensity) {
    density = curDensity;
    updateResources(); // recreate all bitmaps and paints at new density
}
```

## MapLayerData<T> Async Loading Pattern

```java
MapLayerData<List<Amenity>> data = new MapLayerData<List<Amenity>>() {
    @Override
    protected List<Amenity> calculateResult(QuadRect latLonBounds, int zoom) {
        return searchAmenities(latLonBounds, zoom); // background thread
    }
};
// In onPrepareBufferImage:
data.queryNewData(tileBox); // fires AsyncTask only when view moved enough
// In touch/draw: data.getResults() — may be null until first result arrives
```

Register a `DataReadyCallback` to trigger `mapView.refreshMap()` when data arrives.

## Gesture Veto System

Layers implement `isMapGestureAllowed(MapGestureType)` returning `false` to block a gesture type globally. First `false` wins; no feedback to user. Add a toast/haptic when blocking in a new layer. Examples: `CompassMode.NORTH_IS_UP` blocks rotation; `MeasurementToolLayer` blocks two-finger tap.

## Animation Threading

`AnimateDraggingMapThread` runs as a daemon thread and posts viewport mutations via `baseHandler`. Never call view methods directly from this thread. Frame rate caps:
- 20 fps (idle, `LIMITED_MAX_FRAME_RATE`)
- 60 fps (animation)
- 120 fps (active touch, `USER_INTERACTION`)

Heavy main-thread work (dialog inflation, large layout passes) starves the Handler queue and causes visible animation stutter.

## Settings → Layer Wiring

Connect settings to rendering in `MapLayers.createLayers()`, not inside layer `onDraw()`:
```java
settings.MAP_TRANSPARENCY.addListener(alpha -> {
    app.runInUIThread(() -> {
        mapTileLayer.setAlpha(alpha);
        mapView.refreshMap();
    });
});
```

## Gotchas

- `addLayer()` requires TWO z-order arguments — omitting the second silently places the layer at the wrong depth in one pipeline
- Layer removal (`removeLayer()`) during the draw loop causes inconsistent state — only add/remove layers outside the draw cycle (activity startup/teardown or via posted `Runnable`)
- `currentViewport` is a snapshot — layers caching the tileBox between frames see stale rotation/zoom during animation
- `volatile` fields (`mapRenderer`, `stopped`) are used without synchronized blocks — mutations happen on one thread; reads are informational only
- Android Auto uses a different density (`getCarViewDensity()`) — DP-to-pixel conversions using `resources.getDisplayMetrics().density` produce wrong-sized icons in car mode
- Settings listeners from `MapLayers` run on background thread — always wrap in `app.runInUIThread()` before mutating layer state
