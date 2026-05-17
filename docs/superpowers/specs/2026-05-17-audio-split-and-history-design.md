# Audio Split & Download History Design

## Overview

Two features for yt_audio_downloader:

1. **Auto-split long audio**: Download complete audio first, then split into overlapping segments if duration exceeds threshold. Segments stay grouped in one task card for MCP-friendly summarization.
2. **Download history**: Persist task metadata to local JSON so history survives app restart.

## Feature 1: Long Audio Auto-Split

### Parameters

| Parameter | Default | Notes |
|-----------|---------|-------|
| Max segment duration | 2h30m (9000s) | Configurable; actual AI limit ~2h30m, not exactly 3h |
| Overlap duration | 10min (600s) | Configurable |
| Split method | ffmpeg `-c copy` | Stream copy, no re-encoding, completes in seconds |

### Flow

1. User clicks Download → full audio downloads as before (single progress bar)
2. Download completes → detect actual file duration via ffprobe
3. If duration ≤ threshold → mark completed, single file (existing behavior, unchanged)
4. If duration > threshold → enter split phase:
   - Calculate segment boundaries with overlap
   - Run ffmpeg to split into segments
   - Delete original full file after successful split
   - Update task with segment list
5. UI shows one task card with all segments listed inside

### Overlap Algorithm

Given `totalDuration`, `maxSegment`, `overlap`:

```
segments = []
start = 0
while start < totalDuration:
    end = min(start + maxSegment, totalDuration)
    segments.append((start, end))
    start = end - overlap  # next segment starts 10min before current ends
```

Example: 4h12m audio, maxSegment=2h30m, overlap=10min:
- Part 1: 0:00 → 2:30:00 (2h30m)
- Part 2: 2:20:00 → 4:12:30 (1h52m, overlaps Part 1 by 10min)

### File Naming

- Original: `Title.opus` (deleted after split)
- Segments: `Title_Part1.opus`, `Title_Part2.opus`, ...

### Task Status Updates

Current statuses: `fetchingInfo` → `downloading` → `completed`

New statuses: `fetchingInfo` → `downloading` → `splitting` → `completed`

`splitting` shows a progress indicator while ffmpeg runs.

### Data Model Changes

`DownloadTask` gains:

```dart
List<SegmentInfo> segments;  // empty if not split

class SegmentInfo {
  final int index;          // 1-based part number
  final Duration start;     // start time in original audio
  final Duration end;       // end time in original audio
  final Duration duration;  // actual duration of this segment
  final String filePath;    // path to segment file
}
```

When `segments` is non-empty, the task card shows each segment with its own duration and file path.

### New File

- `lib/services/audio_splitter.dart` — uses ffprobe for duration detection and ffmpeg for splitting

### UI Changes

`DownloadTaskCard`:
- When `segments` is empty → existing layout (unchanged)
- When `segments` is non-empty → show segment list, each with duration and open-folder button
- Card header shows "Split into N segments (Xmin overlap)"
- `splitting` status shows progress indicator with "Splitting..." label

## Feature 2: Download History

### Storage

- Path: `<getApplicationDocumentsDirectory()>/YTAudio/history.json`
- Format: JSON array of task metadata objects
- Encoding: UTF-8

### Record Schema

```json
{
  "id": "1716000000000",
  "url": "https://youtube.com/watch?v=xxx",
  "title": "Video Title",
  "author": "Channel Name",
  "durationSeconds": 15150,
  "downloadedAt": "2026-05-17T10:30:00Z",
  "status": "completed",
  "outputFilePath": "C:\\...\\YTAudio\\Title.opus",
  "segments": []
}
```

When split, `outputFilePath` is null and `segments` contains:

```json
{
  "segments": [
    {"index": 1, "startSeconds": 0, "endSeconds": 9000, "filePath": "...\\Title_Part1.opus"},
    {"index": 2, "startSeconds": 8400, "endSeconds": 15150, "filePath": "...\\Title_Part2.opus"}
  ]
}
```

### New File

- `lib/services/history_service.dart` — load/save history JSON, append on download complete

### Behavior

- App startup: load history.json into `_tasks` map
- Download completes (with or without split): append record to history.json
- History displayed in existing list UI (no new screen needed)
- Records loaded in reverse chronological order (newest first)
