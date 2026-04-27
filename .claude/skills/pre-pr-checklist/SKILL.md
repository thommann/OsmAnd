---
name: pre-pr-checklist
description: "
  Run OsmAnd's pre-PR validation checklist before creating a pull request. Checks compilation,
  translation placeholder consistency, lint, security-critical file review, and module
  dependency rules. Use before creating a pull request, when finalizing a feature branch,
  or when checking if changes are ready to merge. Trigger phrases: "pre-PR checklist",
  "ready to merge", "prepare PR", "before pull request". Do NOT use as a substitute for
  running instrumented tests on a real device for UI changes.
---

## Checklist

### 1. Compile check (always run first)

```bash
./gradlew :OsmAnd:compileDebugKotlin
./gradlew :OsmAnd-java:compileJava
./gradlew :OsmAnd-shared:bundleDebugAar
```

For the CI-verified build variant:
```bash
./gradlew assembleNightlyFreeLegacyFatDebug
```

### 2. Translation validation (MUST run if strings.xml was modified)

```bash
./gradlew validateTranslations
```

This is a **hard build failure** (throws `GradleException`) on printf placeholder mismatch between English and any translated locale file. Run it any time you:
- Add a new string with `%s`, `%d`, `%1$d`, etc. format specifiers
- Change the format specifiers in an existing string
- Add a new `strings.xml` entry at all

The validator checks pattern `/%([0-9]+\$)?[sSdD]/` across all `res/values-*/strings.xml` and `res/values-*/phrases.xml`.

### 3. Lint (informational, never blocking)

```bash
./gradlew :OsmAnd:lintNightlyFreeLegacyFatDebug
```

Lint has `abortOnError false` — it never blocks the build. Review the report for `NewApi` warnings (APIs above minSdk 24) that affect real user devices.

### 4. Security-critical file audit

If any of these files were modified, flag for extra review:

| File | Risk |
|------|------|
| `OsmAnd/src/net/osmand/plus/inapp/util/Security.java` | Google Play IAP signature verification |
| `OsmAnd/src-huawei/net/osmand/plus/inapp/CipherUtil.java` | Huawei IAP signature verification |
| `OsmAnd/src/net/osmand/plus/inapp/InAppPurchaseHelper.java` | Billing token lifecycle |
| `OsmAnd/src-google/net/osmand/plus/inapp/InAppPurchaseHelperImpl.java` | Google Play billing |
| `OsmAnd/src-huawei/net/osmand/plus/inapp/InAppPurchaseHelperImpl.java` | Huawei billing |
| `OsmAnd/src/net/osmand/plus/plugins/osmedit/oauth/**` | OSM OAuth flow |
| `OsmAnd-api/src/net/osmand/aidlapi/**/*.aidl` | Third-party IPC contract |
| `.github/workflows/*.yml` | CI/CD pipeline integrity |

```bash
git diff --name-only HEAD~1 | grep -E '(Security\.java|CipherUtil\.java|InAppPurchase|oauth|aidlapi/.*\.aidl|\.github/workflows)'
```

### 5. Billing parallelism check

If any billing-related change was made in `src-google/`, verify the same fix is applied in `src-huawei/` and vice versa:

```bash
git diff --name-only HEAD~1 | grep -E 'src-(google|huawei)'
```

Both `InAppPurchaseHelperImpl.java` variants must stay synchronized.

### 6. New strings placement check

New strings must be at the **beginning** of `OsmAnd/res/values/strings.xml`:

```bash
git diff OsmAnd/res/values/strings.xml | head -50
# New entries should appear near the top of the diff (line ~10, not line ~1000)
```

### 7. AIDL contract check

If `IOsmAndAidlInterface.aidl` was modified:

```bash
git diff OsmAnd-api/src/net/osmand/aidlapi/IOsmAndAidlInterface.aidl
# Verify: only additions at the end of the file
# No lines deleted, no lines inserted in the middle
```

### 8. Module dependency rules

- `OsmAnd-java` must have **no** `android.*` imports: `grep -r 'import android\.' OsmAnd-java/src/`
- `OsmAnd-shared/src/commonMain/` must have **no** `android.*` imports: `grep -r 'import android\.' OsmAnd-shared/src/commonMain/`
- `OsmAnd-api` must import **nothing** from `OsmAnd-java` or `OsmAnd-shared`

### 9. AppInitializer order check

If `AppInitializer.java` was modified, verify the initialization order contract:
1. `OsmandSettings` must initialize before `ResourceManager`
2. `ResourceManager` must initialize before `LocationProvider`
3. `reloadIndexesOnStart()` must complete before `initNativeCore()`

Never add a subsystem between these steps without tracing its constructor's dependencies.

## Summary Table

| Check | Command | Failure mode |
|-------|---------|-------------|
| Kotlin compile | `./gradlew :OsmAnd:compileDebugKotlin` | Hard error |
| Java compile | `./gradlew :OsmAnd-java:compileJava` | Hard error |
| Translations | `./gradlew validateTranslations` | Hard error |
| Lint | `./gradlew lint` | Report only |
| Strings placement | `git diff strings.xml` | Manual review |
| Security files | `git diff --name-only` | Manual review |
