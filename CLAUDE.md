# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Reelo** is an Android Flutter app for watching local video files fullscreen in a swipeable Reels/TikTok-style interface. Videos are randomly shuffled from a user-selected folder, with the folder path persisted via SharedPreferences. No internet connection is needed — everything is local.

- **Target**: Android API 26+ (Android 8.0 Oreo), distributed as APK via GitHub Releases
- **Application ID**: `com.hanifimaduddin.reelo`
- **Current state**: MVP implemented and ready for release — the original spec is documented in [REELO_APP_DOCUMENTATION.md](REELO_APP_DOCUMENTATION.md) (Indonesian) for background/rationale, but `lib/` reflects the actual current implementation, which is the source of truth going forward

## Commands

```bash
# Fetch dependencies
flutter pub get

# Run on connected device/emulator
flutter run

# Run tests
flutter test

# Run a single test file
flutter test test/widget_test.dart

# Static analysis / lint
flutter analyze

# Build Android APK (release)
flutter build apk --release

# Build Android APK (debug)
flutter build apk --debug
```

## Dependencies

| Package | Purpose |
|---|---|
| `video_player` ^2.x | Video playback (custom controls, no `chewie` — rolled by hand in `widgets/video_player_item.dart`) |
| `file_picker` ^8.x | Folder selection from device storage |
| `shared_preferences` ^2.x | Persist folder path setting |
| `permission_handler` ^11.x | Runtime storage permissions |
| `path` ^1.x | Path string utilities |
| `flutter_launcher_icons` ^0.14.x (dev) | Generates Android launcher icons from `assets/icon/` |

No external state-management package is used — screens manage their own local state via `StatefulWidget`.

## Architecture

The app has three logical layers:

**Services** (in `lib/services/`):
- `StorageService` — read/write folder path via SharedPreferences
- `FileService` — scan folder for video files and shuffle order
- `PermissionService` — request and check storage permissions

**Screens** (in `lib/screens/`):
- `SplashScreen` — checks SharedPreferences on startup; routes to folder picker or home
- `FolderPickerScreen` — folder selection UI with permission/empty-folder error states
- `HomeScreen` — shows app version, mode choice (Random / Campuran + views basis all-time / 7 days), Filter, Quick Access, Recycle Bin, change folder, reset views; re-scans the folder and excludes Recycle Bin paths before every session
- `VideoFeedScreen` — vertical `PageView.builder` with one video per page (optional `initialIndex`); lazily initializes/disposes `VideoPlayerController`s in a ±3 window around the current index; records one view per video per app run; queue bottom sheet; Quick Access bookmark toggle
- `FilterScreen` — not-yet-filtered, non-binned videos one at a time in a `Dismissible`: swipe right = keep, swipe left = add to Recycle Bin; both add the path to the `filtered` list (views untouched)
- `GalleryScreen(isBin)` — 3-column thumbnail grid for Quick Access or Recycle Bin; tap plays via `VideoFeedScreen`, long-press selects; QA: remove; Bin: restore / permanent delete

**Widgets** (in `lib/widgets/`):
- `VideoPlayerItem` — per-video playback UI: tap to pause/resume, ±10s seek buttons, progress bar; pause overlay shows copyable file name, views, position chip (opens queue), home button

**Mute**: per-video, SharedPreferences list `muted`, loaded once in `main()` into a static set (`StorageService.isMuted/setMuted`); screens call `setVolume(0)` when creating a controller, `VideoPlayerItem` toggles it (button in pause overlay, plus a volume-off button while playing muted).

**Virtual folders**: SharedPreferences string lists `quick_access` / `recycle_bin` / `filtered` (`StorageService.getList/setList`). Missing files are pruned when a gallery opens.

**Native channel** `reelo/native` (`MainActivity.kt`, called via `FileService.thumbnail/scan`): `thumbnail` = `MediaMetadataRetriever` frame at 10% of duration (≥1s), JPEG cached in `cacheDir/thumbs`; `scan` = `MediaScannerConnection` after deletes.

**Views**: stored in SharedPreferences key `views` as JSON `{path: {t: allTimeCount, r: [epochMs in last 7 days]}}` (`StorageService`). Mixed mode = `FileService.mixedQueue`: alternates random order and fewest-views-first order, no duplicates.

**Version**: `appVersion` in `lib/main.dart` comes from `--dart-define=APP_VERSION` set by `release.yml` from the git tag (shows `dev` locally).

**User flow**: Open app → check saved folder → if none, show folder picker → home (pick mode) → build queue → auto-play fullscreen → swipe up/down to navigate, tap to pause/resume.

## Releasing

Push a tag matching `vX.Y.Z` (e.g. `git tag v1.0.0 && git push origin v1.0.0`) to trigger `.github/workflows/release.yml`, which builds a signed release APK and attaches it to a new GitHub Release. Release signing reads `android/key.properties` (gitignored locally; decoded from `KEYSTORE_BASE64`/`KEYSTORE_PASSWORD`/`KEY_PASSWORD`/`KEY_ALIAS` GitHub Secrets in CI) — falls back to debug signing if absent, so local `flutter run --release` works without a keystore. `.github/workflows/ci.yml` runs `flutter analyze` + `flutter test` on every push/PR to `main`.

## Android Storage Permissions

Storage permission varies by API level — this must be handled correctly:

| Android version | API | Permission |
|---|---|---|
| Android 8–12 | 26–32 | `READ_EXTERNAL_STORAGE` |
| Android 13+ | 33+ | `READ_MEDIA_VIDEO` |

Declare both in `AndroidManifest.xml` and use `permission_handler` to request at runtime.

Permanent delete (Recycle Bin) needs write access: `MANAGE_EXTERNAL_STORAGE` ("All files access", API 30+) or `WRITE_EXTERNAL_STORAGE` (API 26–29, plus `requestLegacyExternalStorage` for 29) — see `PermissionService.requestDeletePermission`.

## Supported Video Formats

`.mp4`, `.mkv`, `.avi`, `.mov`, `.webm`, `.3gp` — `.mp4` (H.264) is the most universally compatible.

## Linting

Uses `flutter_lints` rules defined in [analysis_options.yaml](analysis_options.yaml). Run `flutter analyze` before committing.
