# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Flutter desktop/mobile app that downloads YouTube audio as OPUS files. Wraps the `yt-dlp` CLI for metadata fetching and audio extraction, with optional `ffmpeg` conversion.

## Build & Run Commands

```bash
# Run the app (Windows desktop)
flutter run -d windows

# Run the app (Android)
flutter run -d android

# Analyze code
flutter analyze

# Run tests
flutter test

# Run a single test file
flutter test test/widget_test.dart
```

## External Dependencies

The app requires these CLI tools installed and available on PATH:

- **yt-dlp** — YouTube metadata and audio download. On Windows, the app also checks `%USERPROFILE%\.local\bin` and `%LOCALAPPDATA%\Microsoft\WinGet\Links`.
- **ffmpeg** — Audio format conversion (AudioConverter service). On Windows, checks `%LOCALAPPDATA%\Microsoft\WinGet\Links`.

## Architecture

```
lib/
  main.dart                    → App entry, MaterialApp with Material 3
  screens/home_screen.dart     → Main UI: URL input, download orchestration, task list
  services/youtube_service.dart→ yt-dlp wrapper: fetchVideoInfo(), downloadAudioAsOpus()
  services/audio_converter.dart→ ffmpeg wrapper: convertToOpus() (currently unused in flow)
  models/download_task.dart    → DownloadTask model + TaskStatus enum
  widgets/download_task_card.dart → Card widget per task with progress, status badge, open-folder
```

### Download Flow

1. User pastes YouTube URL → `HomeScreen._startDownload()`
2. `YoutubeService.fetchVideoInfo()` calls `yt-dlp --dump-json` to get metadata
3. `YoutubeService.downloadAudioAsOpus()` calls `yt-dlp -f bestaudio -x --audio-format opus` to download and extract audio in one step
4. Files saved to `~/Documents/YTAudio/` (desktop) or app external storage `/YTAudio/` (Android)
5. `AudioConverter` exists as a standalone service but is not called in the current flow (yt-dlp handles conversion directly)

### State Management

`HomeScreen` uses `setState` with a `Map<String, DownloadTask>` keyed by timestamp. No state management library.

## Key Details

- **Flutter SDK**: ^3.10.7, **Dart**: matches SDK version
- **Target platforms**: Windows desktop (primary), Android
- **Output format**: OPUS at 128K bitrate
- **Progress parsing**: yt-dlp stdout is parsed for `XX.X%` patterns
- **The existing widget test** (`test/widget_test.dart`) is the default Flutter template and does not match this app — it references `MyApp` and a counter that don't exist
