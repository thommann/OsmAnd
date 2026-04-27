---
name: debug-search-ranking
description: "
  Diagnose unexpected search result ranking in OsmAnd's multi-tier search engine: phrase match
  weight, ELO-based travel score, priority constants, and the 8-step ResultCompareStep chain.
  Use when a search result appears at the wrong position, address search is missing results,
  POI search returns unexpected items, or when debugging SearchUICore ranking. Trigger phrases:
  search result wrong order, search not finding, wrong search result, debug search.
  Do NOT use for routing or map rendering issues.
---

## Key source files

- `OsmAnd-java/src/main/java/net/osmand/search/SearchUICore.java` — orchestrates search phases, `setDebugMode()`, double-registration of `SearchAddressByNameAPI`
- `OsmAnd-java/src/main/java/net/osmand/search/core/SearchResult.java` — `getSearchDistance()` priority score, `getUnknownPhraseMatchWeight()`, ELO bonus
- `OsmAnd-java/src/main/java/net/osmand/search/core/SearchCoreFactory.java` — inner classes `SearchAddressByNameAPI`, `SearchAmenityByTypeAPI`, implicit POI type activation logic
- `OsmAnd-java/src/main/java/net/osmand/search/core/RegionPriorityProvider.java` — 50 km radius band bucketing

## Critical: SearchResult.getSearchDistance() is NOT a distance

```java
// getSearchDistance() returns a PRIORITY SCORE, not meters:
// = priority - 1/(1 + priorityDistance * distanceMeters)
// Lower value = better result. The -1/(1+...) term is bounded [0, 1].
// Use MapUtils.getDistance() for actual geographic distance in meters.
```

## Step 1: Enable debug mode

```java
// In SearchUICore:
SearchUICore core = app.getSearchUICore().getCore();
core.setDebugMode(true);
// This enables verbose logging of each ResultCompareStep evaluation
```

## Step 2: Trace phrase match weight

Phrase match weight (0–100 scale) is computed in `SearchResult.getUnknownPhraseMatchWeight()`:

```
Weight components:
1. ObjectType.getTypeWeight() — base weight by object category (city=65, street=56, POI=50, etc.)
2. Word match completeness — partial matches score lower
3. Proximity bonus — results near the viewport center score higher
4. ELO rating bonus — Wikipedia/travel articles add up to +66 points (!)
   A highly-rated Wikipedia article can OUTRANK nearby address results with the same name.
```

**To check ELO impact**: Search for a place name that has a Wikipedia article. The article may outrank nearby addresses due to its ELO score.

## Step 3: Check SearchAddressByNameAPI double registration

`SearchAddressByNameAPI` is registered **twice** in `SearchUICore.init()`:
- Short-distance instance: priority 500, radius 0–200 km
- Long-distance instance: priority 700, radius 200–500 km

If an expected address isn't appearing, check which instance is active for the current radius level (look at `SearchSettings.getRadiusLevel()`).

## Step 4: Check RegionPriorityProvider band

Files are bucketed into 50 km radius bands. Searching at `radiusLevel=1` only queries files in the nearest band. A target just over a band boundary won't appear until the user taps 'Search more' to expand the radius.

```java
// RadiusLevel bands: 1=first 50km, 2=50-150km, 3=150-300km, etc.
// SearchSettings.getRadiusLevel() shows current level
```

## Step 5: Check implicit POI type activation

`SearchAmenityByTypeAPI` self-activates when the first search word (>=2 chars) exactly matches a POI type name, even without explicit selection. This sets `phrase.unselectedPoiType` and treats remaining words as a name filter — potentially hiding address results.

```java
// Check if an unintended POI type is being matched:
SearchPhrase phrase = core.getPhrase();
if (phrase.getUnselectedPoiType() != null) {
    // POI type auto-matched — this narrows results to that type
    LOG.debug("Auto-matched POI type: " + phrase.getUnselectedPoiType());
}
```

## Step 6: Check synthetic street names

Street names starting with `'<'` (e.g., `<CityName>`) are internal OsmAnd artifacts for postcodes and unnamed areas. They must be filtered before display:

```java
if (street.getName().startsWith("<")) continue; // synthetic — skip
```

## Common search bugs

| Symptom | Likely cause |
|---------|-------------|
| Top result is a Wikipedia article | ELO bonus elevating travel content |
| Address not found near location | RegionPriorityProvider band boundary |
| All results are one POI type | Implicit POI type activation |
| Street names show in weird format | Synthetic streets leaking to UI |
| Second search shows no results | `cancelPrev` flag stuck true after orientation change |
| Location listener updates hidden dialog | Listener not unregistered on `hide()` |
