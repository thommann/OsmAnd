---
name: add-gpx-parameter
description: "
  Add a new computed GPX track statistic in the Kotlin Multiplatform shared module.
  Touches five files: GpxParameter enum, GpxTrackAnalysis accumulation logic, GpxDatabase
  schema and migration, GpxDbHelper persistence, and GpxDataItem accessor. Use when adding
  a new track metric, implementing a new GPX analysis field, or extending track statistics.
  Trigger phrases: "add GPX parameter", "new track statistic", "GPX analysis field",
  "track metric". Do NOT use for the deprecated OsmAnd-java GPX classes (GPXTrackAnalysis,
  GPXUtilities) — new work goes in OsmAnd-shared only.
---

## Before You Start

Read these files:
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/GpxParameter.kt` — enum with type annotations
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/GpxTrackAnalysis.kt` — accumulation fields and logic
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/GpxDatabase.kt` — DB schema and migrations
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/GpxDbHelper.kt` — read/write persistence
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/GpxDataItem.kt` — typed accessors

## Steps

### 1. Add enum entry to GpxParameter

Open `GpxParameter.kt`, add a new entry following the existing pattern:

```kotlin
MY_METRIC(Float::class, "MY_METRIC_COLUMN", 0f),
// or for nullable:
MY_OPTIONAL_METRIC(Float::class, "MY_OPTIONAL_METRIC_COLUMN", null),
```

The column name string becomes the SQLite column name. Once shipped, never change it.

### 2. Add accumulation in GpxTrackAnalysis

Open `GpxTrackAnalysis.kt`:

```kotlin
// Add field:
var myMetricTotal: Float = 0f
var myMetricCount: Int = 0

// In updatePointAnalysis() or prepareInformation(), add accumulation logic:
fun updateMyMetric(wptPt: WptPt, prevPt: WptPt?) {
    val value = wptPt.extensions["my_metric"]?.let {
        KAlgorithms.parseDoubleSilently(it)?.toFloat() // ALWAYS use silent parsers
    } ?: return
    myMetricTotal += value
    myMetricCount++
}
// Compute final value:
val myMetric: Float get() = if (myMetricCount > 0) myMetricTotal / myMetricCount else 0f
```

**Use `KAlgorithms.parseDoubleSilently()`** for all extension map parsing — never `String.toDouble()` which throws on malformed input.

### 3. Add DB column and migration in GpxDatabase

Open `GpxDatabase.kt`:

```kotlin
// Increment DB version:
const val DB_VERSION = 18 // was 17

// Add column constant in the columns object:
const val MY_METRIC_COLUMN = "my_metric_column"

// Add to CREATE TABLE statement:
"$MY_METRIC_COLUMN REAL,"

// Add migration in onUpgrade():
if (oldVersion < 18) {
    db.execSQL("ALTER TABLE $GPX_TABLE_NAME ADD COLUMN $MY_METRIC_COLUMN REAL")
}
```

### 4. Wire persistence in GpxDbHelper

Open `GpxDbHelper.kt`, add to the read and write methods:

```kotlin
// In writeGpxDataItemToDb() ContentValues block:
values.put(GpxDatabase.MY_METRIC_COLUMN, item.getParameter(GpxParameter.MY_METRIC) as Float?)

// In readGpxDataItemFromCursor() block:
val myMetric = cursor.getFloat(cursor.getColumnIndexOrThrow(GpxDatabase.MY_METRIC_COLUMN))
item.setParameter(GpxParameter.MY_METRIC, myMetric)
```

### 5. Add typed accessor in GpxDataItem

Open `GpxDataItem.kt`:

```kotlin
val myMetric: Float
    get() = getParameter(GpxParameter.MY_METRIC) as? Float ?: 0f
```

## Common Mistakes

1. **String parsers throwing**: Using `extensions["key"]!!.toFloat()` throws on malformed data. Always use `KAlgorithms.parseDoubleSilently(it)?.toFloat() ?: defaultValue`.

2. **Missing DB migration**: Adding a column to the CREATE TABLE but not to the `onUpgrade()` migration means existing users' databases lack the column and get SQLiteException on read.

3. **Stale generalTrack/generalSegment**: `GpxFile.generalTrack` and `generalSegment` are lazily built merged views. After structural modifications (adding/removing tracks), call `removeGeneralTrackIfExists()` then `addGeneralTrack()`. Forgetting this causes stale analysis results.

4. **Non-thread-safe map read**: `GpxDbHelper.readingItemsMap` is a standard `MutableMap`, not a Stately concurrent map. Only access it from within the reader coroutine context.

## Verify

```bash
./gradlew :OsmAnd-shared:bundleDebugAar
./gradlew :OsmAnd:compileDebugKotlin
```

On device: load a GPX track and navigate to its statistics page. The new metric should appear. Check that existing tracks (pre-migration) also show a sensible default value.
