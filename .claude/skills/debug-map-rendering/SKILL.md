---
name: debug-map-rendering
description: "
  Diagnose OsmAnd map rendering issues including layer z-order conflicts, dual-pipeline null
  pointer crashes, density scaling problems, and canvas vs OpenGL behavioral divergence. Use
  when the map shows visual artifacts, a layer is not appearing, there are NPEs in rendering
  code, or when debugging OpenGL vs Canvas rendering differences. Trigger phrases: "map not
  rendering", "layer not showing", "rendering NPE", "map visual artifact", "debug rendering".
  Do NOT use for routing or navigation issues (use debug-routing instead).
---

## Diagnostic Framework

### Layer not appearing at all

**Check 1: Is the layer registered?**
```bash
grep -n "addLayer" OsmAnd/src/net/osmand/plus/views/MapLayers.java
# Verify your layer appears in createLayers()
```

**Check 2: Z-order conflict?** Check `MapLayers.createLayers()` for a layer already at the same z-value. Two layers at the same z draw in registration order — visually they overlap but both render.

**Check 3: drawInScreenPixels() mismatch?** 
- `true` = canvas is pre-rotated with the map (for geographic overlays like GPX tracks)
- `false` = canvas is in screen space (for UI elements like the scale bar)

Getting this wrong makes geographic overlays spin with map rotation, or UI elements rotate oddly.

**Check 4: Is `setVisible(false)` set somewhere?** Search for calls to `layer.setVisible(false)` on your layer instance.

### NPE in rendering code

**The #1 cause**: Missing null guard on `getMapRenderer()`.

```java
// WRONG — NPE during startup and in Canvas mode:
getMapRenderer().requestRender();

// CORRECT:
MapRendererView renderer = getMapRenderer();
if (renderer != null) renderer.requestRender();
```

This NPE only reproduces when: (a) app is starting, (b) user switches from OpenGL to Canvas mode in Settings → Troubleshooting.

**Check rendering null in layer code**:
```bash
grep -n 'getMapRenderer()\.' OsmAnd/src/net/osmand/plus/views/layers/MyLayer.java
# Each call without a preceding null-check is a potential NPE
```

### Rendering works in Canvas mode but not OpenGL (or vice versa)

**Canvas-only code path**: `onDraw()` is the canvas path. If you only implemented `onDraw()` with no OpenGL counterpart, the layer is invisible in OpenGL mode.

**OpenGL-only code path**: If your layer implements `onUpdateFrame(MapRendererView renderer)` and only updates GPU collections there, it won't render in Canvas mode.

For dual-pipeline support:
```java
@Override
public void onDraw(Canvas canvas, RotatedTileBox tileBox, DrawSettings settings) {
    if (hasMapRenderer()) return; // let OpenGL handle it — skip Canvas path
    // Canvas drawing code here
}

@Override
public void onUpdateFrame(MapRendererView renderer) {
    if (renderer == null) return;
    // Update GPU collections here
}
```

### Icons appear wrong size in Android Auto

```java
// WRONG — uses phone screen density:
int px = (int) (dp * getResources().getDisplayMetrics().density);

// CORRECT — handles CarView density:
float density = mapView.isCarView() ? mapView.getCarViewDensity() : mapView.getDensity();
int px = (int) (dp * density);
```

Check `onPrepareBufferImage()` for density change detection:
```java
float curDensity = view.isCarView() ? view.getCarViewDensity() : view.getDensity();
if (this.density != curDensity) {
    density = curDensity;
    updateResources(); // recreate all bitmaps at new density
}
```

### Layer renders stale data during map animation

`RotatedTileBox` is a per-frame snapshot. Layers that cache the `tileBox` between frames see stale rotation/zoom during animation:

```java
// WRONG — caching leads to stale data during pan/zoom:
private RotatedTileBox cachedTileBox;
@Override public void onDraw(Canvas c, RotatedTileBox tileBox, DrawSettings s) {
    cachedTileBox = tileBox; // stale on next frame
}

// CORRECT — always use the tileBox passed to the current frame
```

### Rendering style / visual properties wrong

Map visual properties (colors, line widths, icon sizes) come from `resources/rendering_styles/` XML files, NOT from Java/Kotlin code. Hardcoding colors breaks night/day mode.

```bash
# Find the rendering rule for a specific map feature:
grep -r 'weatherTempContours' OsmAnd/src/net/osmand/plus/
# Verify the attribute name string matches exactly what's in the .render.xml
```

Contour attribute name strings in `WeatherContour.java` must match native render style keys exactly — typos fail silently.

### Map texture/tile seams visible

Check `MapVectorLayer` z-order — it must be below all data overlays. If it was moved above data overlays, tiles render on top of POIs/routes.

## Quick Reference: Layer Z-Orders

| Z-range | Layer type | Example |
|---------|-----------|--------|
| 0.05–0.30 | Base raster/vector tiles | MapVectorLayer at 0.1 |
| 0.70–0.90 | Data overlays | RouteLayer at 0.7, GPXLayer at 0.9 |
| 2.0–3.5 | Points | POIMapLayer at 2.5, AIDL at 3.5 |
| 5.0–8.0 | UI chrome | ContextMenuLayer at 8 |

Touch events dispatch in **reverse** z-order (highest first). A layer at z=8 consumes taps before a layer at z=2.
