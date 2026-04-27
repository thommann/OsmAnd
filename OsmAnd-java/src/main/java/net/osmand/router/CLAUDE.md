# OsmAnd Routing Engine — `net.osmand.router`

Core bidirectional A* routing over OSM road network data. Produces turn-by-turn navigation instructions. No UI or map-rendering dependencies.

## Entry Points

`RoutePlannerFrontEnd.buildRoute(lat/lon points)` — projects points onto road graph, creates `RoutingContext`, calls `BinaryRoutePlanner.searchRouteInternal()`, post-processes via `RouteResultPreparation`, returns `List<RouteSegmentResult>`.

## Critical Invariants

**Cost is time in seconds, not meters.** `distanceFromStart` and `distanceToEnd` in `BinaryRoutePlanner` are travel time in seconds. The field names are historically misleading. Physical distance is computed separately in `RouteResultPreparation` using coordinate geometry.

**`RoutingContext` is not thread-safe.** One context per route calculation thread. `nativeRoutingContext` holds a raw C++ pointer — never share contexts across threads, never reuse a context after its native counterpart is freed.

**`TurnType` constants are `int`, not enum** — JNI-compatible with the C++ routing engine in OsmAndCore. Converting these to a Java enum breaks the native bridge.

## Algorithm

**Bidirectional A*:** two `PriorityQueue`s (forward/reverse, `graphDirectSegments`/`graphReverseSegments`). Each iteration expands the frontier with lower f(n) = g(n) + `heuristicCoefficient` × h(n). When forward and reverse frontiers share a segment, a `FinalRouteSegment` is produced.

**Heuristic:** `squareRootDist31()` (fast approximation, not exact). With `heuristicCoefficient > 1`, routes may be suboptimal. Set `heuristicCoefficient = 1.0` for correctness testing.

**Tile loading:** road data loaded lazily from .obf tiles into `RoutingSubregionTile` cache. When memory > 90% of `memoryLimitation`, `unloadUnusedTiles()` evicts by score. Eviction does not immediately free memory (GC lag). Set `memoryLimitation` below 50% of available heap.

**Restrictions:** `proccessRestrictions()` builds two lists — `segmentsToVisitPrescripted` (forced by 'only' restrictions) and `segmentsToVisitNotForbidden` (allowed after removing 'no' restrictions). If any 'only' restriction fires, only those segments are allowed.

**Memory estimates:** `STANDARD_ROAD_VISITED_OVERHEAD=150` bytes, `IN_QUEUE=220` bytes are compile-time approximations, not measured values. Monitor actual JVM heap for OOM issues.

## Pluggable Vehicle Profile

`VehicleRouter` interface — `GeneralRouter` implements it via XML routing profile config. Key methods:
- `acceptLine()` — filter roads
- `defineRoutingSpeed()` — m/s
- `defineSpeedPriority()` — preference multiplier
- `calculateTurnTime()` — penalty seconds
- `defineRoutingObstacle()` — barrier cost

New routing profiles are added via XML config files in `resources/routing/` — no Java changes needed.

**`routeService` enum dispatch:** `RouteProvider.calculateRouteImpl()` switches on `params.mode.getRouteService()`. To add a new backend: add a `RouteService` variant and a branch in `calculateRouteImpl()`.

## `RouteResultPreparation`

2,548 lines with 100+ edge cases for turn classification. Adding new turn-detection logic frequently breaks existing cases. Regression-test with: roundabouts, motorway junctions, U-turns, keep-left forks. There is no comprehensive turn-detection test suite.

**Turn thresholds:** 5° and 45° bearing angle boundaries for straight/turn classification.

## gotchas

- `distanceFromStart` = seconds, not meters — the most common downstream confusion
- `penaltyForReverseDirection < 0` disables reverse movement and silently disables bidirectional search — check `ctx.planRouteIn2Directions()` return value
- `findRouteSegment()` silently falls back zoom 17 → 15 → 14 when no road found — always check snap distance
- Segment revisits (`alertFasterRoadToVisitedSegments`) expected but indicate inadmissible heuristic when frequent; high count (>5% of visited segments) suggests `heuristicCoefficient` is too aggressive
- `RouteDataObject` coordinate arrays (`pointsX`, `pointsY`, `types`) are public but documented as immutable — mutating them corrupts `GeneralRouter`'s `evalCache`
- Area routing removes intermediate turn points — navigation inside pedestrian zones is silently incomplete
- `GPS_POSSIBLE_ERROR = 7` metres constant in `RoutePlannerFrontEnd` controls road-snap threshold; increasing helps rural areas but can snap to wrong roads in cities
