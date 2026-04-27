# OsmAnd Settings System — `net.osmand.plus.settings`

Complete infrastructure for typed, profile-aware, observable preferences. `OsmandSettings` is the ~3,569-line monolithic registry. Every user-visible setting in the app is a `public final OsmandPreference<T>` field here.

## Preference Registration

```java
// In OsmandSettings constructor:
public final CommonPreference<Boolean> ENABLE_FEATURE =
    registerBooleanPreference("enable_feature", false)
        .makeProfile()   // per ApplicationMode (omit for global)
        .makeShared()    // include in backup/export
        .cache();        // hot-read optimization — invalidates on mode switch only
```

Preference string keys must be **globally unique** — no namespace enforcement. Search `OsmandSettings.java` for your key before registering.

**Field declaration order matters** for backup export ordering (stored as `LinkedHashMap`). Add new preferences at the logical end of their domain group.

## Per-Mode vs Global Storage

| Builder call | Storage file | Use when |
|--------------|-------------|----------|
| `.makeProfile()` | `net.osmand.settings.<modeKey>` | Value should differ by navigation mode |
| `.makeGlobal()` | `net.osmand.settings` | Single value across all modes |

`makeGlobal()` ≠ `makeShared()`. Global = single value; Shared = included in backup. A preference can be global AND shared.

**Reading profile-scoped preferences:**
```java
pref.get()            // current ApplicationMode
pref.getModeValue(mode) // specific mode — use when iterating all profiles
```

Never cache `pref.get()` across mode switches. `setApplicationMode()` must be the only way to switch modes — do not manipulate the preferences file directly.

## ApplicationMode Registry

```java
// Built-in modes defined at class load:
public static final ApplicationMode CAR = createBase("car", ...).icon(...).reg();
// Custom modes loaded at runtime:
ApplicationMode.initCustomModes(); // called from OsmandSettings constructor
```

`ApplicationMode.values()` filters by `AVAILABLE_APP_MODES` — use `ApplicationMode.allPossibleValues()` when you need all registered modes including custom ones.

Built-in mode string keys (e.g., `"car"`, `"bicycle"`) are **stable API** — never rename them.

## Backup/Export System

The backup pipeline: `SettingsHelper` → `SettingsExporter` (writes ZIP + `items.json`) → one `SettingsItem` subclass per domain (profile, global, GPX, favorites, etc.).

Import: `SettingsItemsFactory.createItem()` dispatches on `SettingsItemType` string → `readFromJson()` on each item → `pref.readFromJson(json, appMode)` writes to preference.

To add a new exportable domain:
1. Create `MyDomainSettingsItem extends SettingsItem`
2. Add a `SettingsItemType` enum value
3. Add `MyDomainExportType implements IExportType`
4. Register in `ExportType` enum

`writeToJson(json, null)` = global scope; `writeToJson(json, appMode)` = profile scope.

## Parallel Delimited-String Storage (Storages)

`ImpassableRoadsStorage`, `IntermediatePointsStorage`, and `SettingsMapPointsStorage` store multi-field objects as parallel comma-delimited strings. Every field has its own SharedPreferences key; all parallel lists must stay the same length. Use the size-aware getter helpers when reading — never parse raw strings directly.

## Preference Observation

```java
// Store listener in a field — lambdas are WeakReference-held and GC'd immediately:
private final StateChangedListener<Boolean> myListener = (val) -> updateUI();
preferences.MY_PREF.addListener(myListener); // field keeps it alive
// Remove when done:
preferences.MY_PREF.removeListener(myListener);
```

## Plugin-Conditional Override

```java
preference.setRelatedPlugin(myPlugin); // returns defaultValue when plugin disabled
```

## Settings UI Patterns

**Fragments:** All settings screens extend `BaseSettingsFragment` (which extends `PreferenceFragmentCompat`). They use `OsmAndPreferencesDataStore` as the `PreferenceDataStore` adapter — XML-declared preferences auto-route through `OsmandSettings`.

**Bottom sheets:** Per-preference edit dialogs extend `BasePreferenceBottomSheet`. Result flows back via `Fragment.onActivityResult()` or callback lambda.

**Two preferences with boolean inversion in `OsmAndPreferencesDataStore`:** `DISABLE_WRONG_DIRECTION_RECALC` and `DISABLE_OFFROUTE_RECALC` — `getBoolean` returns `!storedValue` and `putBoolean` stores `!value`. Only affects code going through the DataStore adapter (XML preference screens).

## Gotchas

- `setPreference(key, value, mode)` silently returns `false` on type mismatch — no exception, no log
- `.cache()` only invalidates on mode switch — stale if two threads write the same preference concurrently or if different processes share preferences
- All SharedPreferences writes use synchronous `commit()` — avoid in tight loops (perf impact)
- `OSMAND_THEME` on import: if value is `SYSTEM_DEFAULT` but Android < Q, silently downgraded to `LIGHT` only during import, not runtime `get()`
- `ApplicationModeBean.checkAndReplaceInvalidValues()` silently corrects bad data on import — check the warnings list after import if profile appearance is wrong
