---
name: kmp-actuals-guide
description: "
  Guide for adding a new KMP expect declaration in commonMain and implementing actuals in
  androidMain and iosMain, following OsmAnd-shared platform abstraction patterns. Use when
  adding a new platform capability to OsmAnd-shared, implementing a new expect/actual pair,
  or checking for missing actuals. Trigger phrases: "add KMP actual", "expect actual",
  "KMP platform abstraction", "add platform-specific code to shared module". Do NOT use for
  Android-only code that doesn't need to be shared with iOS.
---

## Before You Start

Read these files:
- `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/util/PlatformUtil.kt` — `expect object`, initialized via `initialize()`
- `OsmAnd-shared/src/androidMain/kotlin/net/osmand/shared/util/PlatformUtil.kt` — Android `actual object`
- `OsmAnd-shared/src/iosMain/kotlin/net/osmand/shared/util/PlatformUtil.kt` — iOS `actual object`
- `OsmAnd-shared/src/androidMain/kotlin/net/osmand/shared/io/NativeFile.kt` — File abstraction actual
- `OsmAnd-shared/src/iosMain/kotlin/net/osmand/shared/io/NativeFile.kt` — iOS actual with NSFileManager

**Platform rule**: Never import `android.*`, `java.io.*` (except `java.io.File` via KMP), or `UIKit` in `commonMain`. All platform divergence goes through `expect`/`actual`.

## Steps

### 1. Define the expect declaration in commonMain

Create or modify a file in `OsmAnd-shared/src/commonMain/kotlin/net/osmand/shared/`:

```kotlin
// For a utility function:
expect fun platformSpecificFormat(pattern: String, vararg args: Any?): String

// For a class:
expect class NativeMyThing(path: String) {
    fun exists(): Boolean
    fun readText(): String
}

// For an injectable service (prefer this for stateful platform objects):
// Add to PlatformUtil as a lateinit var, initialized via initialize()
```

### 2. Implement Android actual

Create `OsmAnd-shared/src/androidMain/kotlin/net/osmand/shared/<package>/MyThing.kt`:

```kotlin
import android.content.Context
import java.io.File

actual class NativeMyThing actual constructor(private val path: String) {
    actual fun exists(): Boolean = File(path).exists()

    actual fun readText(): String {
        return try {
            File(path).readText()
        } catch (e: Exception) {
            // Translate to a KMP-safe exception or empty string:
            ""
        }
    }
}
```

**WeakReference for Context**: If Android Context is needed:
```kotlin
actual class NativeMyThing actual constructor(path: String) {
    // Never hold strong Context reference — use WeakReference:
    private val contextRef: WeakReference<Context> = WeakReference(PlatformUtil.getContext())
    // ...
}
```

### 3. Implement iOS actual

Create `OsmAnd-shared/src/iosMain/kotlin/net/osmand/shared/<package>/MyThing.kt`:

```kotlin
import platform.Foundation.*

actual class NativeMyThing actual constructor(private val path: String) {
    actual fun exists(): Boolean =
        NSFileManager.defaultManager.fileExistsAtPath(path)

    actual fun readText(): String {
        val nsString = NSString.stringWithContentsOfFile(
            path, NSISOLatin1StringEncoding, null) ?: return ""
        return nsString.toString()
    }
}
```

**iOS memory safety**: Use `memScoped { }` for C-interop allocations. iOS `NativeFile.listFiles()` returns file names, not full paths — reconstruct with `"$directory/$filename"`.

**iOS network is stubbed**: `NetworkAPIImpl.kt` in iosMain throws `NotImplementedError` for all methods. Do not rely on HTTP calls from iOS-targeted code.

### 4. Verify parity

```bash
# Check expect declarations:
grep -rn "^expect " OsmAnd-shared/src/commonMain/

# Check Android actuals:
grep -rn "^actual " OsmAnd-shared/src/androidMain/

# Check iOS actuals:
grep -rn "^actual " OsmAnd-shared/src/iosMain/
```

Each `expect` in commonMain must have matching `actual` in BOTH androidMain and iosMain with identical signatures.

### 5. Wire initialize() if needed

If the new actual needs platform initialization (e.g., needs Android `Context`):

```kotlin
// In androidMain PlatformUtil.initialize(context):
MyNewService.initialize(context)
```

Missing `initialize()` causes `UninitializedPropertyAccessException` with no helpful message — the most common KMP bug.

## Common Mistakes

1. **Missing initialize()**: `PlatformUtil`, `Localization`, `LoggerFactory` all use `lateinit` — calling before `initialize()` gives `UninitializedPropertyAccessException`, not a useful error.

2. **SimpleDateFormat in singleton**: `SharedDateFormatter` uses `SimpleDateFormat` in a singleton (not thread-safe). Synchronize externally for multi-threaded access.

3. **iOS String.format() limitations**: iOS `StringExtensions.kt` implements `%s`, `%d`, `%f`, `%x` but NOT flag characters like `%-10s` (left-align) or `%+d` (force sign). Tests passing on JVM may fail on iOS.

4. **KLock is just Any**: `typealias KLock = Any` — no compiler enforcement. Passing the wrong object as a lock produces data races with no compile error.

## Verify

```bash
./gradlew :OsmAnd-shared:bundleDebugAar  # Android actual
./gradlew :OsmAnd-shared:jvmTest         # JVM common tests
```
