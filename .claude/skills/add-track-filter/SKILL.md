---
name: add-track-filter
description: "
  Add a new GPX track filter type in the Kotlin Multiplatform shared module: FilterType enum
  entry, BaseTrackFilter subclass, TrackFilterSerializer support, and TrackFilterList
  registration. Use when implementing a new track filtering criterion, adding a new filter
  to the track library, or creating a new GPS data filter. Trigger phrases: "add track filter",
  "new filter type", "filter tracks by", "GPX filter". Do NOT use for the deprecated
  OsmAnd-java filter classes or for Android-only track display preferences.
---

## Before You Start

Read these files:
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/filters/BaseTrackFilter.kt` — abstract base
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/filters/TrackFilterType.kt` — FilterType enum
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/filters/TrackFilterSerializer.kt` — custom compact format
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/filters/TrackFilterList.kt` — factory registration
- An existing example: `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/filters/DateTrackFilter.kt`

**Warning**: `TrackFilterSerializer` uses a custom compact string format, NOT JSON. Format changes break deserialized filters silently. Always add a version prefix before encoding changes.

## Steps

### 1. Add FilterType enum entry

Open `TrackFilterType.kt`:

```kotlin
MY_FILTER(
    titleId = R.string.my_filter_title,
    iconId = R.drawable.ic_my_filter,
    category = FilterCategory.PERFORMANCE  // or GENERAL, LOCATION, etc.
),
```

### 2. Create the filter class

Create `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/gpx/filters/MyTrackFilter.kt`:

```kotlin
class MyTrackFilter(
    filterType: TrackFilterType = TrackFilterType.MY_FILTER
) : BaseTrackFilter(filterType) {

    // Filter parameters:
    var minValue: Float = 0f
    var maxValue: Float = Float.MAX_VALUE

    override fun isTrackAccepted(gpxDataItem: GpxDataItem): Boolean {
        val value = gpxDataItem.myMetric // GpxDataItem accessor
        return value in minValue..maxValue
    }

    override fun isEnabled(): Boolean {
        return minValue > 0f || maxValue < Float.MAX_VALUE
    }

    override fun initWithValue(baseFilter: BaseTrackFilter) {
        if (baseFilter is MyTrackFilter) {
            minValue = baseFilter.minValue
            maxValue = baseFilter.maxValue
        }
    }

    override fun isSameValue(filter: BaseTrackFilter): Boolean {
        return filter is MyTrackFilter &&
            filter.minValue == minValue &&
            filter.maxValue == maxValue
    }
}
```

### 3. Add serialization in TrackFilterSerializer

Open `TrackFilterSerializer.kt`. Add encode and decode cases:

```kotlin
// In encodeFilter():
is MyTrackFilter -> buildString {
    append(FILTER_VERSION_PREFIX) // always include version
    append(filter.minValue)
    append(FIELD_SEPARATOR)
    append(filter.maxValue)
}

// In decodeFilter():
TrackFilterType.MY_FILTER -> {
    val parts = encoded.removePrefix(FILTER_VERSION_PREFIX).split(FIELD_SEPARATOR)
    MyTrackFilter().apply {
        minValue = KAlgorithms.parseDoubleSilently(parts.getOrNull(0))?.toFloat() ?: 0f
        maxValue = KAlgorithms.parseDoubleSilently(parts.getOrNull(1))?.toFloat() ?: Float.MAX_VALUE
    }
}
```

### 4. Register in TrackFilterList factory

Open `TrackFilterList.kt`, add to the filter instantiation map:

```kotlin
TrackFilterType.MY_FILTER -> MyTrackFilter()
```

### 5. Add UI (Android side)

For the filter UI, add a slider or toggle in `OsmAnd/src/net/osmand/plus/configmap/tracks/appearance/` following the pattern of existing filter controls in `GpsFiltersCard` or `TracksFiltersHelper`.

## Common Mistakes

1. **Silent format change**: Any change to the compact string format in `TrackFilterSerializer` breaks deserialization of existing persisted filters. Old values parse as the wrong type or fall back to defaults silently. Add a version prefix.

2. **Non-silent parser**: Using `parts[0].toFloat()` throws on corrupt stored data. Always use `KAlgorithms.parseDoubleSilently(parts.getOrNull(0))?.toFloat() ?: default`.

3. **Missing `isSameValue()`**: If `isSameValue()` always returns false, the filter list considers every preference change as a state change and triggers unnecessary re-filtering.

4. **`isEnabled()` consistency**: If `isEnabled()` returns false when the filter is at its default (pass-all) state, the filter list can skip it during evaluation. Ensure the default values make `isEnabled()` return `false`.

## Verify

```bash
./gradlew :OsmAnd-shared:bundleDebugAar
./gradlew :OsmAnd:compileDebugKotlin
```

On device: open My Places → Tracks → Filter tracks. The new filter should appear. Apply it, navigate away, return — the filter state should persist correctly.
