# OsmAnd-java Core Library — `net.osmand`

Platform-independent Java library: binary .obf parsing, routing engine, search, OSM data model, rendering style rules, and geographic utilities. Runs on plain JVM and Android without modification. No Android SDK imports anywhere.

## Package Map

| Package | Role |
|---------|------|
| `binary/` | OBF file reader — `BinaryMapIndexReader` + 5 adapter delegates |
| `router/` | Bidirectional A* routing engine; `RoutePlannerFrontEnd` is the entry point |
| `search/core/` | Pluggable search engine; `SearchUICore` + `SearchCoreFactory` |
| `data/` | Canonical geo data models (`Amenity`, `City`, `TransportRoute`, `RotatedTileBox`) |
| `gpx/` | GPX parse/write — **deprecated**, migrating to `OsmAnd-shared` |
| `osm/` | OSM primitive model, `MapPoiTypes` registry, OAuth |
| `render/` | Rendering style XML parser and evaluator |
| `util/` | Stateless geo-math (`MapUtils`, `Algorithms`, `OpeningHoursParser`) |
| `map/` | `OsmandRegions` world-region hierarchy |

## Critical: BinaryMapIndexReader

- **Not thread-safe** — create one instance per thread, each with its own `RandomAccessFile`
- **Blocking I/O** — never call from the main/UI thread
- **Implement `Closeable`** — always close in `try-with-resources` or `finally`; leaking exhausts file descriptors on Android
- Lazy encoding-rule initialization seeks the file as a side effect of first `MapIndex` access — pre-warm before mixing with sequential reads
- Two constructors: one calls `init()` automatically, one with `init=false` does not — always verify which is used

## Coordinate System Contract

Four systems coexist — mixing them silently produces wrong spatial results:

| System | Type | Usage | Convert |
|--------|------|-------|--------|
| WGS84 | `double lat/lon` | User-facing | — |
| 31-bit tile | `int x31/y31` | Map/POI/Address storage | `MapUtils.get31TileNumberX/Y()` |
| Zoom-24 | `int x/y` at zoom 24 | Transport stops | Bit-shift from 31-bit |
| Screen pixels | `float px/py` | `RotatedTileBox` projection | `tileBox.getPixXYFromLatLon()` |

`squareDist31TileMetric()` only works on x31/y31. `QuadRect` bounding boxes for geographic data often have `top > bottom` (inverted Y) — always call `QuadRect.invertedY()` before spatial containment checks.

## Binary OBF Parsing Patterns

**Protobuf tag-switch:** every parser reads `codedIS.readTag()`, extracts field number via `WireFormat.getTagFieldNumber(t)`, dispatches in a `switch`, skips unknown fields with `skipUnknownField(t)` (forward compatibility).

**Limit push-pop:** before any nested message, push: `long old = codedIS.pushLimitLong(section.length); parseSection(); codedIS.popLimit(old);`

**Delta-encoded coordinates:** stored as signed deltas, shifted left by `SHIFT_COORDINATES=5`. Accumulated: `int x = (codedIS.readSInt32() << SHIFT_COORDINATES) + px; px = x;`

**Deferred string resolution:** object names are single-char string-table indices during parsing; resolved after the block's `STRINGTABLE` is read. Never inspect `BinaryMapDataObject.objectNames` mid-parse.

**ID encoding:** `ObfConstants` encodes entity type in low/high bits of `long id`. Use `ObfConstants.getOsmObjectId(id)` — never compare raw IDs across different entity classes.

## Routing Engine

Entry point: `RoutePlannerFrontEnd.buildRoute(points)` → projects onto road graph → `BinaryRoutePlanner.searchRouteInternal()` (bidirectional A*).

**Cost = travel time in seconds**, not physical distance. `distanceFromStart` field is misleadingly named — it is seconds.

**Not thread-safe:** one `RoutingContext` per calculation, one calculation per thread. `RoutingContext.nativeRoutingContext` holds a raw C++ pointer — never share contexts across threads.

**Tile eviction** does not immediately free memory (relies on GC). Set `memoryLimitation` conservatively (below 50% of available heap) to leave headroom.

**`TurnType` constants are `int`, not `enum`** — JNI-compatible with the C++ engine. Never convert to enum.

**findRouteSegment()** silently falls back from zoom 17 → 15 → 14. Check snap distance before assuming a valid start/end point.

## Search Engine

`SearchUICore` is the public facade. Search APIs are registered as static inner classes of `SearchCoreFactory`. To add a new source: implement `SearchCoreAPI` and call `core.registerAPI()` in `SearchUICore.init()`.

`SearchAddressByNameAPI` is registered **twice** (short-distance and long-distance instances). When debugging address search, check both.

Street names starting with `'<'` (e.g., `<CityName>`) are synthetic OsmAnd artifacts — filter them before display.

`SearchResult.getSearchDistance()` is NOT geographic distance — it is a priority-distance score. Use `MapUtils.getDistance()` for actual meters.

## Data Model Gotchas

- `MapObject.getName()` may return GZIP-compressed data (` gz ` prefix) — always use the getter, never the raw field
- `Amenity.subType` is semicolon-delimited — use `getMainSubtype()` for display
- `TransportStop.routesIds` must be sorted — binary search used internally
- `Ring.closeWithOtherRing()` is an incomplete stub (TODO comments in source) — don't rely on it
- `RotatedTileBox` is not thread-safe — construct a fresh one per rendering frame
- `City.listOfStreets` may be null before population — use `getStreets()` (returns emptyList)

## GPX (Deprecated Layer)

`GPXFile`, `GPXUtilities`, `GPXTrackAnalysis`, `GpxParameter` are all `@Deprecated`. New GPX work goes in `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/`. The replacement is active; migration is in progress. Do not add fields to the deprecated classes unless they are also added to the shared module.

`WptPt.distance` is a cumulative analysis value — always call `GPXTrackAnalysis.prepareInformation()` before reading it.

## Rendering Style Engine

Property IDs are assigned by **field declaration order** in `RenderingRuleStorageProperties` — never reorder existing fields (silently breaks all parsed binary rule storage).

`minzoom` comparator direction is **inverted**: a rule with `minzoom=15` matches when request zoom is ≤15 (more zoomed out). Verify against the custom comparator in `RenderingRuleProperty`.

`ifElseChildren` = first match wins (switch). `ifChildren` = all evaluated (apply). Mixing these produces incorrect rule evaluation.

Attribute references prefixed `$` are resolved by calling `visitRule()` on the named `renderingAttribute` at search time — circular references cause stack overflow with no guard.

## Collection Strategy

Use GNU Trove primitives for hot paths:
- `TLongObjectHashMap` instead of `HashMap<Long, T>` (avoids Long boxing)
- `TIntArrayList` instead of `ArrayList<Integer>`
- `TIntObjectHashMap` instead of `HashMap<Integer, T>`

This is critical for routing (50k+ segments) and binary reader (millions of coordinate deltas).

## Utilities

`OperationLog`: wrap any potentially slow multi-step operation:
```java
OperationLog log = new OperationLog("loadMapData").startOperation();
// ... work ...
log.finishOperation("loaded " + count + " objects");
// Only logs if > 100ms (configurable)
```

`Algorithms.isEmpty()` — OsmAnd's null+empty string check, used pervasively. Prefer over inline null checks.
