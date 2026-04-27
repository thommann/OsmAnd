---
name: add-osmand-preference
description: "
  Register a new typed preference in OsmandSettings.java with the correct scope and fluent
  chain, wire it to settings UI, and ensure makeProfile/makeShared/cache flags are correct.
  Use when adding a new user setting, creating a configurable option, or implementing a
  preference toggle. Trigger phrases: "add a setting", "new preference", "add preference",
  "store user setting". Do NOT use for plugin-owned preferences (call plugin's
  registerBooleanPreference directly), or for temporary in-memory state (use a plain field).
---

## Before You Start

Read these files:
- `OsmAnd/src/net/osmand/plus/settings/backend/OsmandSettings.java` — all 400+ preferences; search for your key first
- `OsmAnd/src/net/osmand/plus/settings/backend/preferences/CommonPreference.java` — fluent builder
- `OsmAnd/src/net/osmand/plus/settings/backend/preferences/EnumStringPreference.java` — for enum prefs
- `OsmAnd/src/net/osmand/plus/settings/backend/ApplicationMode.java` — profile modes and their keys

**Before adding**: grep OsmandSettings.java for your proposed key string — keys must be globally unique with no namespace enforcement. A duplicate silently overwrites the first registration.

## Steps

### 1. Choose scope and type

| Need | Builder call | Storage |
|------|-------------|--------|
| Same value for all navigation modes | `.makeGlobal()` | `net.osmand.settings` |
| Different value per mode | `.makeProfile()` | `net.osmand.settings.<modeKey>` |
| Include in backup/export | `.makeShared()` | (modifier, not storage) |
| Read every render frame | `.cache()` | (modifier — invalidates on mode switch only) |

`makeGlobal()` and `makeShared()` are orthogonal: a preference can be global AND included in backup.

### 2. Add the field in OsmandSettings

Open `OsmAnd/src/net/osmand/plus/settings/backend/OsmandSettings.java`. Add the field in the **logically related domain group** (not at the end of file — there are groups for routing, display, safety, etc.):

```java
// Boolean preference, per-profile, included in backup:
public final CommonPreference<Boolean> ENABLE_MY_FEATURE =
    registerBooleanPreference("enable_my_feature", false)
        .makeProfile().makeShared();

// Enum preference:
public final CommonPreference<MyEnum> MY_FEATURE_MODE =
    registerEnumStringPreference("my_feature_mode",
        MyEnum.DEFAULT, MyEnum.values(), MyEnum.class)
        .makeProfile().makeShared();

// Integer with per-mode defaults:
public final CommonPreference<Integer> MY_THRESHOLD =
    registerIntPreference("my_threshold", 100)
        .makeProfile();
// Set mode-specific defaults in the initializer block:
{
    MY_THRESHOLD.setModeDefaultValue(ApplicationMode.CAR, 200);
    MY_THRESHOLD.setModeDefaultValue(ApplicationMode.BICYCLE, 50);
}
```

### 3. Read the preference

```java
// Current ApplicationMode value:
boolean enabled = settings.ENABLE_MY_FEATURE.get();
// Specific mode value (use when iterating profiles):
boolean carEnabled = settings.ENABLE_MY_FEATURE.getModeValue(ApplicationMode.CAR);
// NEVER cache pref.get() across mode switches — always re-fetch
```

### 4. Observe changes

```java
// Store listener in an instance field — lambdas are WeakReference-held and GC'd immediately!
private final StateChangedListener<Boolean> featureListener = enabled -> {
    app.runInUIThread(() -> updateMyFeature(enabled));
};

// In onResume / init:
settings.ENABLE_MY_FEATURE.addListener(featureListener);
// In onPause / destroy (symmetric):
settings.ENABLE_MY_FEATURE.removeListener(featureListener);
```

### 5. Add settings UI entry

For a simple toggle in an existing settings screen, add a `<SwitchPreference>` to the relevant `preferences_*.xml` in `OsmAnd/res/xml/`. `OsmAndPreferencesDataStore` auto-routes XML preferences through `OsmandSettings`.

For a custom picker (color, distance, enum), create a `BasePreferenceBottomSheet` subclass in `OsmAnd/src/net/osmand/plus/settings/bottomsheets/`.

**Warning**: `DISABLE_WRONG_DIRECTION_RECALC` and `DISABLE_OFFROUTE_RECALC` are intentionally value-inverted in `OsmAndPreferencesDataStore` (getBoolean returns `!storedValue`). Only two preferences have this inversion — don't replicate it.

### 6. Include in backup (optional)

If `.makeShared()` is set, the preference automatically exports with `ProfileSettingsItem`. For a new export domain (e.g., a whole new data category), see `add-settings-export-type`.

## Common Mistakes

1. **Key collision**: Two preferences with the same string key — the second `register*Preference()` call silently overwrites the first. Always grep before adding.

2. **`setPreference(key, value, mode)` silent failure**: Type mismatch returns `false` with no exception, no log. If a preference value isn't sticking, check you're passing the right Java type.

3. **`.cache()` with concurrent writes**: `.cache()` invalidates only on mode switch, not on concurrent writes. Don't use `.cache()` on preferences modified from background threads.

4. **`commit()` in loops**: All SharedPreferences writes use synchronous `commit()`. Calling `set()` in a loop (e.g., bulk import) blocks the thread on every write. Batch if possible.

## Verify

```bash
./gradlew :OsmAnd:compileDebugKotlin
```

On device: navigate to the settings screen, toggle the preference, kill and restart the app, verify the value is persisted. For profile preferences, switch modes and verify independence.
