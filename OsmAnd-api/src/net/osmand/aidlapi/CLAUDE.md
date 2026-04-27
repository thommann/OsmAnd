# OsmAnd Public AIDL API — `net.osmand.aidlapi`

The public IPC contract exposed to third-party Android apps. **Binary-compatible stability is mandatory** — any breaking change silently breaks all existing third-party integrations.

## Golden Rules

1. **Only append methods to `IOsmAndAidlInterface.aidl`** — never insert in the middle. AIDL transaction codes are positional. There is an explicit comment at line 124 of the file.
2. **Deprecated methods stay forever** — append a replacement method at the end; never remove the old one.
3. **Every new data type needs two files**: a `.aidl` stub (for the AIDL compiler) and a `.java` full `Parcelable` implementation.
4. **ClassLoader must be set before every `getParcelable()` call**:
   ```java
   bundle.setClassLoader(MyType.class.getClassLoader());
   MyType obj = bundle.getParcelable("key");
   ```
   Omitting this causes `ClassNotFoundException` in the remote process.

## Data Type Pattern (AidlParams)

All data objects extend `AidlParams` (Bundle-indirection pattern):

```java
public class AFavorite extends AidlParams {
    private String name;
    private double latitude;

    public AFavorite(String name, double lat, double lon) { ... }
    public AFavorite(Parcel in) { readFromParcel(in); } // required
    public static final Creator<AFavorite> CREATOR = ...; // required

    @Override
    public void writeToBundle(Bundle bundle) {
        bundle.putString("name", name);
        bundle.putDouble("latitude", latitude);
    }

    @Override
    public void readFromBundle(Bundle bundle) {
        bundle.setClassLoader(AFavorite.class.getClassLoader()); // REQUIRED
        name = bundle.getString("name");
        latitude = bundle.getDouble("latitude");
    }
}
```

Bundle keys are magic strings — **always define them as `private static final String` constants** and use the constant in both `writeToBundle` and `readFromBundle`. The live `SearchResult` bug (`"otherName"` vs `"otherNames"` key mismatch) is an example of what happens without this discipline.

## Naming Conventions

| Class role | Naming pattern | Example |
|------------|---------------|--------|
| Domain data object | `A` prefix | `ALatLon`, `AFavorite`, `AMapPoint` |
| Method parameters | `Params` suffix | `AddFavoriteParams`, `NavigateParams` |
| Service interface | `I` prefix | `IOsmAndAidlInterface`, `IOsmAndAidlCallback` |
| Constants | Descriptive suffix | `OsmandAidlConstants`, `OsmAndCustomizationConstants` |

Bundle keys: lowercase camelCase string literals (e.g., `"latitude"`, `"layerId"`). Method verbs: `add*`, `remove*`, `update*`, `get*`, `register*`, `unregister*`.

## Async Callbacks

Long-running or streaming operations use `register*/unregister*` method pairs:
- `register*()` accepts `long intervalMs` and `IOsmAndAidlCallback` binder, returns `long callbackId`
- Minimum interval is `1000ms` (`OsmandAidlConstants.MIN_UPDATE_TIME_MS`); lower values return `MIN_UPDATE_TIME_MS_ERROR`
- `callbackId == -1L` means not yet registered
- Caller stores the returned ID and passes it to `unregister*()` to stop updates
- No automatic cleanup on client disconnect — always call unregister

## Error Return Conventions

- Methods return `boolean` (success/failure) or `int` status code
- `OsmandAidlConstants.OK_RESPONSE = 0`, negative values for errors
- File-copy errors: `-1001` to `-1005` (see `CopyFileParams`)
- `lat=0.0, lon=0.0` in `NavigateParams` means "use current device location" — not a null signal
- Zoom `0` in `SetMapLocationParams` means "keep current zoom"

## Collections in Bundle

| Collection type | Write | Read |
|-----------------|-------|------|
| `List<String>` | `putStringArrayList` | `getStringArrayList` |
| `List<Parcelable>` | `putParcelableArrayList` | `setClassLoader` then `getParcelableArrayList` |
| `HashMap<String,String>` | `putSerializable` | `getSerializable` (Serializable fallback) |

`HashMap` value types must implement `Serializable`. Using a non-Serializable value type causes a runtime crash, not a compile error.

## Icon Name Convention

Icon names in `AMapWidget`, `AMapPoint`, and `AContextMenuButton` are raw string drawable resource names inside OsmAnd's package (e.g., `"ic_action_marker_dark"`). Invalid names fail **silently** at render time — no validation at the AIDL layer.

## Known Bug

`SearchResult.writeToBundle` uses key `"otherNames"` but `readFromBundle` reads key `"otherName"` (missing `'s'`). The `otherNames` field is always null after deserialization. Fix by changing the `readFromBundle` key.
