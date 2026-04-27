---
name: coordinate-systems-reference
description: "
  Reference guide for OsmAnd's four coordinate systems: WGS84 lat/lon, 31-bit tile integers,
  zoom-24 tile integers, and screen pixels. Covers safe conversion methods and common mixing
  bugs. Use when converting between coordinate systems, debugging spatial queries producing
  wrong results, or understanding how OsmAnd stores geographic data internally. Trigger
  phrases: coordinate system, convert coordinates, x31 y31, tile coordinates,
  RotatedTileBox. Do NOT use as implementation guidance — use this as a lookup reference.
---

## Key source files

- `OsmAnd-java/src/main/java/net/osmand/util/MapUtils.java` — `get31TileNumberX/Y()`, `getDistance()`, `squareDist31TileMetric()`, `getLongitudeFromTile()`, `getLatitudeFromTile()`
- `OsmAnd-java/src/main/java/net/osmand/data/RotatedTileBox.java` — all screen-pixel conversion methods; not thread-safe, copy before passing to background threads
- `OsmAnd-java/src/main/java/net/osmand/data/QuadRect.java` — bounding box type; `invertedY()` required for geographic rects

## The Four Systems

| System | Types | Where used | Convert |
|--------|-------|-----------|--------|
| **WGS84** | `double lat, lon` | User-facing, GPS, search | — |
| **31-bit tile** | `int x31, y31` | Map/POI/address storage in OBF | `MapUtils.get31TileNumberX/Y(lon/lat)` |
| **Zoom-24** | `int x, y` at zoom 24 | Transport stops only | Bit-shift from 31-bit |
| **Screen pixels** | `float px, py` | Rendering, touch events | `RotatedTileBox` methods |

Mixing any two systems in arithmetic or spatial queries **silently produces wrong results** — there is no type safety.

## Conversion Patterns

### WGS84 to 31-bit tile

```java
import net.osmand.util.MapUtils;

int x31 = MapUtils.get31TileNumberX(lon); // lon → x31
int y31 = MapUtils.get31TileNumberY(lat); // lat → y31
```

### 31-bit tile to WGS84

```java
double lon = MapUtils.getLongitudeFromTile(31, x31); // x31 → lon
double lat = MapUtils.getLatitudeFromTile(31, y31);  // y31 → lat
// Or via RotatedTileBox:
double lat = tileBox.getLatFromPixel(px, py);
double lon = tileBox.getLonFromPixel(px, py);
```

### WGS84 to Screen pixels

```java
// Always via RotatedTileBox — never compute manually:
float px = tileBox.getPixXFromLon(lon);
float py = tileBox.getPixYFromLat(lat);
// Or combined:
PointF point = tileBox.getPixXYFromLatLon(lat, lon);
```

### Screen pixels to WGS84

```java
double lat = tileBox.getLatFromPixel(px, py);
double lon = tileBox.getLonFromPixel(px, py);
// Or combined:
LatLon latLon = tileBox.getLatLonFromPixel(px, py);
```

### 31-bit to Zoom-24 (transport stops)

```java
// Shift right by (31-24) = 7 bits:
int x24 = x31 >> 7;
int y24 = y31 >> 7;
// Back to 31-bit:
int x31 = x24 << 7;
int y31 = y24 << 7;
```

## Distance Calculations

```java
// Geographic distance (WGS84):
double distMeters = MapUtils.getDistance(lat1, lon1, lat2, lon2);

// Fast approximation (31-bit):
double dist = MapUtils.squareDist31TileMetric(x1_31, y1_31, x2_31, y2_31);
// ONLY works on 31-bit coordinates — using WGS84 values here gives wrong results
```

## QuadRect coordinate inversion

Geographic `QuadRect` bounding boxes frequently have `top > bottom` because latitude increases upward (geographic Y is inverted):

```java
// WRONG — standard containment check:
if (y >= rect.top && y <= rect.bottom) { ... }

// CORRECT — call invertedY() first for geographic QuadRects:
QuadRect geo = rect.invertedY();
if (y >= geo.top && y <= geo.bottom) { ... }
```

## RotatedTileBox safety

`RotatedTileBox` is **not thread-safe** and represents a single viewport snapshot:

```java
// CORRECT — use RotatedTileBox.copy() when passing to background thread:
RotatedTileBox copy = tileBox.copy();
app.runInBackground(() -> processWithCopy(copy));

// WRONG — never use the same tileBox from multiple threads:
app.runInBackground(() -> processWithOriginal(tileBox)); // race condition
```

## Gotchas

- `squareDist31TileMetric()` only works on x31/y31 — using WGS84 lat/lon silently produces astronomically wrong distances
- `RouteDataObject` and `BinaryMapDataObject` use **different** coordinate scales — mixing them in spatial queries produces wrong results
- `ObfConstants.getOsmObjectId(id)` must not be applied to `TransportStop` IDs — the encoding is different
- 31-bit tile coordinates are unsigned — stored as signed `int` but range `[0, 2^31)`. Negative values indicate data corruption
