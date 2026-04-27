---
name: add-aidl-type
description: "
  Add a new AIDL data type: an A-prefix Parcelable data class, an AidlParams Params wrapper
  with ClassLoader-safe Bundle keys as constants, and a new method APPENDED to
  IOsmAndAidlInterface.aidl. Use when exposing a new IPC data type to third-party apps,
  adding public AIDL API surface, or creating a new cross-process data model. Trigger phrases:
  "add AIDL type", "new AIDL data class", "expose to third-party", "AIDL API type".
  Do NOT use for the internal OsmAnd/src aidl service layer (use add-aidl-operation), or for
  modifying existing AIDL methods (binary breaking change).
---

## Before You Start

Read these files:
- `OsmAnd-api/src/net/osmand/aidlapi/IOsmAndAidlInterface.aidl` — line 124 has the critical comment: "NOTE: Add new methods at the end of file!!!"
- `OsmAnd-api/src/net/osmand/aidlapi/AidlParams.java` — Bundle-indirection base class all params must extend
- `OsmAnd-api/src/net/osmand/aidlapi/map/ALatLon.java` — minimal A-prefix data class example
- `OsmAnd-api/src/net/osmand/aidlapi/navigation/NavigateParams.java` — composite Params example
- `OsmAnd-api/src/net/osmand/aidlapi/search/SearchResult.java` — example with the live 'otherName' vs 'otherNames' key mismatch bug

## Steps

### 1. Create the A-prefix data class

Create `OsmAnd-api/src/net/osmand/aidlapi/<category>/AMyObject.java`:

```java
public class AMyObject extends AidlParams {
    // ALWAYS define bundle keys as private static final constants
    // This prevents the SearchResult 'otherName' vs 'otherNames' bug
    private static final String KEY_NAME = "name";
    private static final String KEY_LATITUDE = "latitude";
    private static final String KEY_LONGITUDE = "longitude";

    private String name;
    private double latitude;
    private double longitude;

    // Public constructor for callers:
    public AMyObject(@NonNull String name, double lat, double lon) {
        this.name = name;
        this.latitude = lat;
        this.longitude = lon;
    }

    // REQUIRED: Parcel constructor
    public AMyObject(Parcel in) { readFromParcel(in); }

    // REQUIRED: CREATOR
    public static final Creator<AMyObject> CREATOR = new Creator<AMyObject>() {
        @Override public AMyObject createFromParcel(Parcel in) { return new AMyObject(in); }
        @Override public AMyObject[] newArray(int size) { return new AMyObject[size]; }
    };

    @Override
    public void writeToBundle(Bundle bundle) {
        bundle.putString(KEY_NAME, name);
        bundle.putDouble(KEY_LATITUDE, latitude);
        bundle.putDouble(KEY_LONGITUDE, longitude);
    }

    @Override
    public void readFromBundle(Bundle bundle) {
        // CRITICAL: must set ClassLoader before ANY getParcelable() or getParcelableArrayList()
        // For nested Parcelables: bundle.setClassLoader(ANestedObject.class.getClassLoader())
        bundle.setClassLoader(AMyObject.class.getClassLoader());
        name = bundle.getString(KEY_NAME);
        latitude = bundle.getDouble(KEY_LATITUDE);
        longitude = bundle.getDouble(KEY_LONGITUDE);
    }

    // Getters:
    public String getName() { return name; }
    public double getLatitude() { return latitude; }
    public double getLongitude() { return longitude; }
}
```

### 2. Create the .aidl stub file

Create `OsmAnd-api/src/net/osmand/aidlapi/<category>/AMyObject.aidl`:

```aidl
package net.osmand.aidlapi.<category>;
parcelable AMyObject;
```

### 3. Create the Params wrapper (if the method takes multiple distinct inputs)

Create `OsmAnd-api/src/net/osmand/aidlapi/<category>/MyOperationParams.java` extending `AidlParams` using the same pattern. Bundle key constants, writeToBundle/readFromBundle symmetry.

Create the corresponding `.aidl` stub:
```aidl
package net.osmand.aidlapi.<category>;
parcelable MyOperationParams;
```

### 4. Append the method to IOsmAndAidlInterface.aidl

Open `OsmAnd-api/src/net/osmand/aidlapi/IOsmAndAidlInterface.aidl`. Scroll to the **very end** of the file. Append your new method **after all existing methods**:

```aidl
// DO NOT insert above this line. AIDL transaction codes are positional.
// Adding here preserves binary compatibility with all existing third-party apps.
boolean doMyOperation(in MyOperationParams params);
```

**Never** insert a method in the middle. **Never** remove or reorder existing methods.

### 5. Implement the method in OsmandAidlService and OsmandAidlServiceV2

Both `OsmAnd/src/net/osmand/plus/aidl/OsmandAidlService.java` and `OsmandAidlServiceV2.java` must implement the new method following the validate-then-delegate pattern:

```java
@Override
public boolean doMyOperation(MyOperationParams params) {
    OsmandAidlApi api = getApi("doMyOperation");
    return api != null && api.doMyOperation(params);
}
```

Then implement the business logic in `OsmAnd/src/net/osmand/plus/aidl/OsmandAidlApi.java`.

## Common Mistakes

1. **ClassLoader omission**: Forgetting `bundle.setClassLoader(MyClass.class.getClassLoader())` at the start of `readFromBundle()` causes `ClassNotFoundException` in the remote process. This is the #1 AIDL bug.

2. **Bundle key as string literal**: The `SearchResult` bug — `writeToBundle` uses `"otherNames"`, `readFromBundle` reads `"otherName"` — results in always-null field. Always define keys as `private static final String` constants and use the constant in both methods.

3. **Inserting method in AIDL**: Inserting a method anywhere except the end of `IOsmAndAidlInterface.aidl` shifts all transaction codes for methods after the insertion, silently calling the wrong method on all existing third-party apps.

4. **HashMap with non-Serializable value**: `bundle.putSerializable()` for maps requires the value type implements `Serializable`. Non-Serializable values compile fine but crash at runtime.

## Verify

```bash
./gradlew :OsmAnd-api:compileJava
./gradlew :OsmAnd:compileDebugKotlin
```

Verify the new AIDL method appears at the end of `IOsmAndAidlInterface.aidl` and that both service implementations compile without errors.
