---
name: debug-routing
description: "
  Diagnose OsmAnd routing issues including recalculation not triggering, wrong turn instructions,
  routing performance problems, memory pressure, and snap-to-road failures. Use when routes
  are incorrect, navigation is not recalculating, routing is slow or OOMs, or debugging turn
  instruction generation. Trigger phrases: "routing not working", "wrong turn", "navigation not
  recalculating", "route incorrect", "debug routing", "routing slow". Do NOT use for map
  rendering or search result issues.
---

## Critical: distanceFromStart is SECONDS, not meters

The most common routing confusion:

```java
// In BinaryRoutePlanner and RouteSegmentResult:
distanceFromStart  // = TRAVEL TIME IN SECONDS, NOT physical distance
distanceToEnd      // = TRAVEL TIME IN SECONDS, NOT physical distance
```

Physical distance is computed separately in `RouteResultPreparation` using coordinate geometry. If you see a route "distance" that looks like a travel time, this is why.

## Recalculation not triggering

**Check deviation threshold**:
```java
// In RouteRecalculationHelper:
getDefaultAllowedDeviation() // mode-specific — DIRECT_TO = -1 (never recalculates)
                             // STRAIGHT = 500m
                             // Normal = depends on speed
```

**Check back-off state**:
```java
// After 3 recalculations within 120 seconds, back-off kicks in:
// RECALCULATE_THRESHOLD_COUNT = 3
// RECALCULATE_THRESHOLD_INTERVAL = 120s
// Back-off silently stops recalculation — not an error
```

**Check isPausedOnAADisconnect**: Android Auto disconnect sets `isPausedOnAADisconnect=true`. Generic pause checks that only test `isPauseNavigation` miss this state.

**Debug logging**:
```java
// In RoutingHelper, temporarily enable:
LOG.debug("Deviation check: deviation=" + deviation + " allowed=" + allowed);
```

## Wrong turn instructions

Turn logic lives in `OsmAnd-java/src/main/java/net/osmand/router/RouteResultPreparation.java` — 2,548 lines with 100+ edge cases.

**Test with the routing test suite**:
```bash
./gradlew collectTestResources  # download OBF files first
./gradlew :OsmAnd-java:test --tests "net.osmand.router.RouteResultPreparationTest"
./gradlew :OsmAnd-java:test --tests "net.osmand.router.RouteTestingTest"
```

**Add a new regression test** (see `add-routing-test-case`):
- Edit `OsmAnd-java/src/test/resources/routing/test_routing.json`
- Add entry: `{"name": "my_turn", "start": [...], "end": [...], "expectedTurns": [...]}`

**Turn thresholds**: 5° and 45° bearing angle boundaries for straight/turn classification in `RouteResultPreparation`. Changes here frequently break existing test cases.

## Routing performance / memory

**Check heuristicCoefficient**: Values > 1.0 make routing faster but potentially suboptimal. High `alertFasterRoadToVisitedSegments` count (>5% of visited segments) means the heuristic is inadmissible.

**Check memoryLimitation**: Should be < 50% of available heap. Tile eviction via `unloadUnusedTiles()` doesn't immediately free memory (GC lag). OOM can spike above the limit before GC runs.

**Debug logging for memory**:
```java
// RoutingContext has these fields:
context.visitedSegments      // total segments visited
context.loadedTiles          // total tile loads
context.maxLoadedTiles       // peak concurrent tiles
context.alertFasterRoadToVisitedSegments  // inadmissible-heuristic indicator
```

## Snap-to-road failure

`findRouteSegment()` silently falls back zoom 17 → 15 → 14 when no road is found. Points in areas with sparse road data can snap to roads far from the intended location:

```java
// In RoutePlannerFrontEnd:
// GPS_POSSIBLE_ERROR = 7 metres — increasing helps rural areas
// but can snap to wrong roads in cities
```

Always check snap distance before assuming a valid start/end point:
```java
RouteSegmentResult snappedPoint = frontEnd.findRouteSegment(lat, lon, ctx, null);
if (snappedPoint == null) {
    // No road found within GPS_POSSIBLE_ERROR metres at any zoom
}
```

## Common routing gotchas

| Symptom | Cause |
|---------|-------|
| Route ignores restrictions | `penaltyForReverseDirection < 0` disables bidirectional search |
| Route calculation hangs | `RoutingContext` reused across threads — share one context per thread only |
| Area routing has no turns | Area routing silently removes intermediate turn points |
| GPX-follow route is straight lines | `GPXRouteParams.calculateOsmAndRoute = false` — override to force routing |
| Voice announces wrong turn | `VoiceRouter.currentStatus` race — check `lastFixedLocation` null-safety |
