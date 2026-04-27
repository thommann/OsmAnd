# OsmAnd-shared KMP Common Module — `net.osmand.shared`

Kotlin Multiplatform library shared across Android and iOS. Provides GPX processing, routing colorization, measurement units, OBD2 diagnostics, BLE device handling, color palettes, and UI grid layout — all without platform-specific imports in `commonMain`.

## Platform Abstraction Rules

**Never import `android.*`, `java.io.*` (except `java.io.File` via KMP), or `UIKit` in `commonMain`.** Platform divergence is expressed **only** via `expect`/`actual`:

```kotlin
// commonMain
expect class NativeFile(path: String) {
    fun exists(): Boolean
}
// androidMain
actual class NativeFile actual constructor(path: String) {
    actual fun exists() = File(path).exists()
}
```

Platform singletons (`PlatformUtil`, `Localization`, `LoggerFactory`) use `expect object` with explicit `initialize()` methods that must be called in `Application.onCreate()` (Android) or before any shared code (iOS). Missing `initialize()` causes `UninitializedPropertyAccessException` with no helpful message.

## Key Domain Packages

| Package | Contents |
|---------|----------|
| `gpx/` | Full GPX lifecycle: parse, analyze, DB cache, filter, organize (~50 files) |
| `routing/` | Route colorization by elevation/speed/slope |
| `palette/` | Color palette system (solid and gradient) |
| `units/` | Type-safe measurement unit conversions |
| `obd/` | OBD2 vehicle diagnostics over BLE |
| `io/` | Cross-platform file I/O via Okio |
| `util/` | `KMapUtils`, `KAlgorithms`, `OsmAndFormatter`, expect declarations |
| `xml/` | `XmlPullParser`/`XmlSerializer` expect/actual |
| `grid/` | `ButtonPositionSize` UI layout engine |
| `api/` | Platform abstraction interfaces (`OsmAndContext`, `SQLiteAPI`, `NetworkAPI`) |

## GPX Module

`GpxDbHelper` is the entry point for track management. It uses `ConcurrentMutableMap` (Stately) for thread-safe caching + `SQLiteAPI` for persistence.

**`GpxFile.generalTrack`/`generalSegment` are lazily-merged views** that become stale after structural modifications:
```kotlin
gpxFile.removeGeneralTrackIfExists()
gpxFile.tracks.add(newTrack)           // structural modification
gpxFile.addGeneralTrack()              // rebuild merged view
```
Never mutate tracks and read `generalSegment` without this sandwich.

**GPX extension metadata** is stored as raw strings in `LinkedHashMap<String, String>`. Use the typed accessors on `GpxFile` — never read the map directly. Silent defaults: out-of-range values are clamped (e.g., vertical exaggeration outside 1.0–3.0 → 1.0f) with no log.

**`GpxDbHelper` concurrent read limit** is 4. Always check the return value of the read submission — do not submit directly to the task queue bypassing `GpxDbHelper`.

## Concurrency

Use Stately primitives in contexts accessed from multiple coroutines:
```kotlin
import co.touchlab.stately.collections.ConcurrentMutableMap
import co.touchlab.stately.concurrency.AtomicInt
```

Standard `MutableMap`/`MutableList` only for single-threaded contexts or within synchronization blocks.

## KAsyncTask Pattern

```kotlin
class MyTask : KAsyncTask<Params, Progress, Result>() {
    override suspend fun doInBackground(params: Params): Result { ... }
    override fun onPostExecute(result: Result) { /* main thread */ }
}
```

The base class handles dispatcher switching (Main ↔ IO/Default) and cancellation. Call `publishProgress()` from `doInBackground()` for incremental UI updates. Never call UI code directly from `doInBackground()`.

## K-Prefixed Types

Types prefixed `K` are KMP equivalents of Java originals:
- `KFile` → wraps Okio `Path` + `NativeFile` platform actual
- `KLatLon` → KMP-safe lat/lon pair
- `KMapUtils` → geographic math (mirrors `MapUtils`)
- `KAlgorithms` → includes `parseDoubleSilently()`, `parseIntSilently()` — use these for all untrusted string parsing

`KFile` caches `isDirectory` and `absolutePath` on first access with no invalidation. Do not cache `KFile` instances across file-system mutations.

## Silent Parsing Convention

Always use silent parsers for extension map values:
```kotlin
val elevation = KAlgorithms.parseDoubleSilently(extensions["elevation"]) ?: 0.0
// NOT: extensions["elevation"]!!.toDouble() // throws on malformed input
```

## Routing Colorization

`RouteColorize.ColorizationType.SLOPE` uses bipolar palettes (negative = downhill, positive = uphill). Check `colorizationType.bipolar` before computing the palette midpoint. Passing a non-bipolar palette to a SLOPE colorizer produces wrong colors silently.

## `ButtonPositionSize` Grid Layout

`computeNonOverlap()` may leave buttons overlapping if no collision-free position is found within 1000 iterations (20 stuck attempts). After calling, verify the returned layout if exact non-overlap is required.

The `DEBUG_PRINT` flag on the companion object is mutable global state — always reset it (try/finally pattern) if changed in tests.

## Gotchas

- `GpxDbHelper.readingItemsMap` is a standard `MutableMap`, not Stately concurrent — only access from within the reader coroutine context
- `KLock` is `typealias KLock = Any` — no compiler enforcement that the right object is used as lock; always use a dedicated lock object
- `SharedDateFormatter` uses `SimpleDateFormat` in a singleton (not thread-safe) — synchronize externally if called from multiple threads
- Listener interfaces (`FilterChangedListener`, `PaletteRepositoryListener`) are not `WeakReference`-held — callers must explicitly remove themselves to avoid leaks
- `TrackFilterSerializer` uses a custom compact string format (not JSON) — treat as a versioned protocol; add a version prefix before changing encoding
