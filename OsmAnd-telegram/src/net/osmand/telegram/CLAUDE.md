# OsmAnd Telegram Companion App — `net.osmand.telegram`

Telegram location-sharing companion that bridges the Telegram API (TdLib) with OsmAnd via AIDL IPC. Users broadcast GPS positions into Telegram chats; other users' positions appear as map points in OsmAnd.

## Architecture

`TelegramApplication` (singleton) → `TelegramService` (foreground Service, long-running) → domain helpers (each single-responsibility) → Fragment UI tabs.

No DI framework — all helpers instantiated in `TelegramApplication.onCreate()` and accessed as public properties:
```kotlin
val app = context.applicationContext as TelegramApplication
app.shareLocationHelper.updateLocation(location)
```

## Service Bitwise Use-Case Flags

`TelegramService` uses bitwise flags to track why it's running:
```kotlin
const val USED_BY_MY_LOCATION = 1      // location sharing active
const val USED_BY_USERS_LOCATIONS = 2  // watching others' locations
```

The service only stops when `usedBy == 0`. Always pass the correct flag to stop intents — a stop for one use case must not affect the other.

## Listener Registration Pattern

```kotlin
// Fragment registers in onResume/onStart:
override fun onResume() {
    super.onResume()
    app.telegramHelper.addListener(this)
    app.osmandAidlHelper.addListener(this)
}

// Fragment unregisters in onPause/onStop:
override fun onPause() {
    super.onPause()
    app.telegramHelper.removeListener(this)
    app.osmandAidlHelper.removeListener(this)
}
```

Listeners are iterated synchronously — all callbacks happen on the thread that triggers the event. There are no `WeakReference` guards here — callers must manually unregister to prevent leaks.

## HandlerThread Periodic Work

Three background threads started in `TelegramService.onCreate()`:
- `SharingServiceThread` — location broadcast, buffer retry
- `TracksUpdateServiceThread` — OsmAnd map point updates
- `WidgetUpdateServiceThread` — UI widget polling

Self-rescheduling loops:
```kotlin
handler.postDelayed({
    doWork()
    handler.postDelayed(this, INTERVAL_MS) // reschedule
}, INITIAL_DELAY_MS)
```

Threads stopped in `onDestroy()` via `thread.quit()`. **Missing step:** remove callbacks before quitting to prevent post-destroy execution:
```kotlin
handler.removeCallbacksAndMessages(null)
thread.quit()
```

## Data Flow

**Outbound (broadcasting):**
`GPS fix → TelegramLocationProvider → ShareLocationHelper.updateLocation()` (applies filters: time interval, distance, accuracy) → `TelegramHelper.editMapLocation()` (reuses existing message) or `sendNewMapLocation()` → TdLib → Telegram servers

**Inbound (displaying others):**
`TdLib message event → TelegramService.onReceiveChatLocationMessages() → LocationMessages.addNewLocationMessage()` (SQLite) → `ShowLocationHelper.startShowMessagesTask() → OsmandAidlHelper.addMapPoint()` (AIDL) → OsmAnd renders point

## SQLite + Memory Dual Storage

`LocationMessages` maintains both a SQLite table and a `ConcurrentLinkedQueue<LocationMessage>`. Reads serve from memory; writes go to both. Buffer expiry only runs lazily on read (60-second debounce) — add an explicit cleanup call in `TelegramService.onDestroy()` or on app start.

## Edit-Before-Send Strategy

`ShareLocationHelper` reuses the same Telegram message for the entire sharing session (minimizes API quota). Before sending: check `ShareChatInfo.currentMapMessageId != null` → call `TelegramHelper.editMapLocation()`. If null → call `sendNewMapLocation()`.

## Settings Persistence

`TelegramSettings` stores `ShareChatInfo` objects in a `ConcurrentHashMap<Long, ShareChatInfo>` — write-through in memory, flushed to `SharedPreferences` only on service stop via `save()`. No dirty-flag optimization — full serialization on every `save()` call.

No settings schema versioning beyond one one-time migration flag. A second migration requires a new integer version key.

## Location Provider Abstraction

`LocationServiceHelper` is abstract; `GmsLocationServiceHelper` (Google FusedLocation) and `AndroidApiLocationServiceHelper` (raw Android LocationManager) are concrete implementations. Selection is flavor-based.

## Gotchas

- `TelegramHelper.instance` is null before initialization — always null-check `getTelegramHelper()` or access via `TelegramApplication` properties (guaranteed non-null after `onCreate()`)
- Three HandlerThreads are `quit()` in `onDestroy()` without canceling queued messages — add `handler.removeCallbacksAndMessages(null)` before `quit()` to prevent post-destroy callbacks
- `InitAppBroadcastReceiver` attempts immediate AIDL reconnect on boot with no backoff — rapid reconnect storm if OsmAnd is in a crash loop
- Compass smoothing uses two `Float[50]` arrays with rolling averages — GC pressure on older hardware; replace with exponential low-pass filter: `smoothed = α * new + (1-α) * smoothed`
- `TelegramSettings.save()` does full serialization of all `ShareChatInfo` objects — called in time-constrained `onDestroy()` — consider `apply()` instead of `commit()`
