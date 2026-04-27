---
name: add-aidl-operation
description: "
  Add a new AIDL operation across all required files in the internal service layer: a Params
  class, optional A-prefix data model, V1 and V2 service stubs, and OsmandAidlApi
  implementation method. Use when adding a new capability to the AIDL service layer, extending
  IPC operations in the OsmAnd app, or exposing a new feature to third-party AIDL clients.
  Trigger phrases: "add AIDL operation", "new AIDL service method", "expose feature to AIDL".
  Do NOT use for the OsmAnd-api module public contract (use add-aidl-type for that). This
  skill handles OsmAnd/src/net/osmand/plus/aidl/ only.
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/aidl/OsmandAidlApi.java` — business logic implementations
- `OsmAnd/src/net/osmand/plus/aidl/OsmandAidlService.java` — V1 stubs (validate-then-delegate)
- `OsmAnd/src/net/osmand/plus/aidl/OsmandAidlServiceV2.java` — V2 stubs (same pattern)
- `OsmAnd/src/net/osmand/plus/aidl/ConnectedApp.java` — per-package permission model
- An existing example: `OsmAnd/src/net/osmand/plus/aidl/navigation/NavigateParams.java`

## Steps

### 1. Create the Params class

Create `OsmAnd/src/net/osmand/plus/aidl/<category>/MyOperationParams.java` using the `AidlParams` Bundle-indirection pattern (see add-aidl-type for full template). Define bundle keys as `private static final String` constants.

### 2. Add to public AIDL interface

Append the new method signature at the END of `OsmAnd/src/net/osmand/aidl/IOsmAndAidlInterface.aidl`. Import the Params class at the top of the file.

### 3. Implement stub in OsmandAidlService (V1)

```java
// In OsmandAidlService.java — always validate then delegate:
@Override
public boolean doMyOperation(in MyOperationParams params) throws RemoteException {
    OsmandAidlApi api = getApi("doMyOperation");
    return api != null && api.doMyOperation(params);
}
```

### 4. Implement stub in OsmandAidlServiceV2

Exact same pattern. V1 and V2 run concurrently — both must implement every method.

### 5. Implement business logic in OsmandAidlApi

```java
// In OsmandAidlApi.java:
public boolean doMyOperation(MyOperationParams params) {
    if (params == null) return false;
    ConnectedApp connectedApp = getConnectedApp(); // permission check
    if (!connectedApp.isEnabled()) return false;

    // Operations on MapActivity require a broadcast intent (not direct call):
    // MapActivity is accessed via broadcast, not direct reference
    Intent intent = new Intent(AIDL_OBJECT_ADDED);
    intent.putExtra("key", params.getData());
    app.sendBroadcast(intent); // MapActivity.onReceive() handles it
    return true;
}
```

**Important**: MapActivity operations must use broadcast intents. OsmandAidlApi holds no direct MapActivity reference.

## Common Mistakes

1. **Skipping V2**: V1 (`OsmandAidlService`) and V2 (`OsmandAidlServiceV2`) run concurrently. A missing implementation in V2 silently breaks clients connecting via the V2 binding.

2. **Direct MapActivity call**: OsmandAidlApi cannot call MapActivity directly — it doesn't hold a live reference. Use broadcast intents (the existing AIDL_* constants) and handle them in MapActivity.

3. **ConnectedApp permission bypass**: Every method must call `getApi()` (which checks `isAppEnabled()`) before doing work. Methods that skip this check bypass the entire per-package permission model.

4. **GPX byte array size**: GPX import via raw byte array has a 256 KB `COPY_FILE_PART_SIZE_LIMIT` per part. For large GPX files, use the chunked copyFile flow.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

Verify both service classes compile and that the method appears in both V1 and V2 with identical signatures.
