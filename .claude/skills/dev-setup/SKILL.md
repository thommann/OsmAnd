---
name: dev-setup
description: "
  Set up a fresh OsmAnd development environment after a clean checkout: collect external
  resources, icons, fonts, and voice assets from sibling repos, then build the debug APK.
  Use when setting up OsmAnd for the first time, after a fresh git clone, when resources
  are missing after a repo sync, or when build errors mention missing drawable or asset files.
  Trigger phrases: set up dev environment, fresh checkout setup, resources missing,
  can't build after clone. Do NOT use if companion repos are not checked out at sibling
  paths (the full CI build requires 7 companion repos).
---

## Key source files

- `OsmAnd/build-common.gradle` — defines all resource-collection tasks (`collectExternalResources`, `copyIcons`, `collectFonts`, `collectVoiceAssets`, `downloadWorldMiniBasemap`, `collectTestResources`)
- `OsmAnd/build.gradle` — app-level build configuration, variant definitions (`NightlyFreeLegacyFat`, etc.)
- `settings.gradle` — lists all included subprojects and companion repo paths

## Prerequisites

OsmAnd expects companion repos checked out as **siblings** of this repo:
```
../OsmAnd-resources/     # icons, rendering styles, voice assets
../OsmAnd-core/          # native C++ core (optional for local dev)
../OsmAnd-core-legacy/   # legacy native core
../OsmAnd-build/         # CI build scripts
../OsmAnd-tools/         # tooling
../OsmAnd-misc/          # miscellaneous
```

For local development, the fat+legacy variant works without building native core from source (uses pre-built libraries).

## Steps

### 1. Collect external resources

```bash
./gradlew collectExternalResources
```

This copies rendering styles, color palettes, default presets, and routing configs from `../../resources/` (OsmAnd-resources) into `OsmAnd/res/`. Run after every OsmAnd-resources update.

### 2. Collect icons

```bash
./gradlew copyIcons
```

Copies SVG-derived icons from `../../resources/icons/` into `OsmAnd/res/drawable-*/`. Icons are **not committed** to this repo — they live in OsmAnd-resources.

### 3. Collect fonts

```bash
./gradlew collectFonts
```

Copies font files (OpenSans, Roboto variants) from `../../resources/rendering_styles/fonts/` into `OsmAnd/assets/fonts/`.

### 4. Collect voice assets

```bash
./gradlew collectVoiceAssets
```

Copies TTS voice config files from `../../resources/voice/` into `OsmAnd/assets/`. Required for navigation voice prompts.

### 5. Download world mini basemap

```bash
./gradlew downloadWorldMiniBasemap
```

Downloads the small world overview map used for the zoomed-out view. Required for the app to show a map at startup.

### 6. Download stars DB (optional — only for astronomy plugin)

```bash
./gradlew downloadStarsDb
```

### 7. Build the debug APK

For local development (fat variant, no native compile required):
```bash
./gradlew assembleNightlyFreeLegacyFatDebug
```

### 8. Prepare test resources (for OsmAnd-java unit tests)

```bash
./gradlew collectTestResources
```

Downloads OBF binary map files needed by `RouteTestingTest`, `SearchUICoreTest`, etc. Without this, those tests silently skip or throw `FileNotFoundException`.

## Compile-only checks (faster)

```bash
# Kotlin only (fastest):
./gradlew :OsmAnd:compileDebugKotlin

# Java core library:
./gradlew :OsmAnd-java:compileJava

# KMP shared module:
./gradlew :OsmAnd-shared:bundleDebugAar
```

## Common Issues

| Symptom | Cause | Fix |
|---------|-------|-----|
| `Resource not found: @drawable/ic_...` | Icons not copied | `./gradlew copyIcons` |
| `Assets folder missing fonts/` | Fonts not collected | `./gradlew collectFonts` |
| `No OBF files found` in routing tests | Test resources missing | `./gradlew collectTestResources` |
| `FileNotFoundException: WorldMiniBasemap` | Basemap not downloaded | `./gradlew downloadWorldMiniBasemap` |
| `Cannot find module OsmAnd-resources` | Companion repo missing | Check sibling directory exists |
| Native tests pass with 0 tests | Native lib absent | Expected — add `getNativeLibPath()` for native tests |
