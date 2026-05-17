# Audio Split & Download History Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add auto-splitting of long audio files into overlapping segments and persist download history across app restarts.

**Architecture:** Download full audio first, then check duration. If over threshold, split with ffmpeg into overlapping segments stored as a list inside the single task. History is a local JSON file loaded at startup and appended on completion.

**Tech Stack:** Flutter/Dart, ffmpeg/ffprobe (system CLI), path_provider, dart:convert

---

## File Structure

| Action | File | Responsibility |
|--------|------|----------------|
| Modify | `lib/models/download_task.dart` | Add `SegmentInfo` class, `segments` field, `splitting` status, JSON serialization |
| Create | `lib/services/audio_splitter.dart` | ffprobe duration detection, segment boundary calculation, ffmpeg splitting |
| Create | `lib/services/history_service.dart` | Load/save history JSON, append records |
| Modify | `lib/screens/home_screen.dart` | Wire splitting into download flow, load/save history |
| Modify | `lib/widgets/download_task_card.dart` | Show segments list and splitting status |
| Create | `test/audio_splitter_test.dart` | Test segment boundary calculation |
| Create | `test/download_task_test.dart` | Test JSON serialization |
| Delete content | `test/widget_test.dart` | Remove broken template test |

---

### Task 1: Update Data Model

**Files:**
- Modify: `lib/models/download_task.dart`

- [ ] **Step 1: Write the failing test**

Create `test/download_task_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:yt_audio_downloader/models/download_task.dart';

void main() {
  test('SegmentInfo serializes to and from JSON', () {
    final seg = SegmentInfo(
      index: 1,
      start: Duration(seconds: 0),
      end: Duration(seconds: 9000),
      duration: Duration(seconds: 9000),
      filePath: '/path/to/file_part1.opus',
    );
    final json = seg.toJson();
    final restored = SegmentInfo.fromJson(json);
    expect(restored.index, 1);
    expect(restored.start.inSeconds, 0);
    expect(restored.end.inSeconds, 9000);
    expect(restored.duration.inSeconds, 9000);
    expect(restored.filePath, '/path/to/file_part1.opus');
  });

  test('DownloadTask with segments serializes to and from JSON', () {
    final task = DownloadTask(
      id: '123',
      url: 'https://youtube.com/watch?v=abc',
      title: 'Test Video',
      author: 'Test Author',
      duration: Duration(seconds: 15150),
      status: TaskStatus.completed,
      outputFilePath: null,
      segments: [
        SegmentInfo(
          index: 1,
          start: Duration(seconds: 0),
          end: Duration(seconds: 9000),
          duration: Duration(seconds: 9000),
          filePath: '/path/to/part1.opus',
        ),
        SegmentInfo(
          index: 2,
          start: Duration(seconds: 8400),
          end: Duration(seconds: 15150),
          duration: Duration(seconds: 6750),
          filePath: '/path/to/part2.opus',
        ),
      ],
    );
    final json = task.toJson();
    final restored = DownloadTask.fromJson(json);
    expect(restored.id, '123');
    expect(restored.title, 'Test Video');
    expect(restored.segments.length, 2);
    expect(restored.segments[0].filePath, '/path/to/part1.opus');
    expect(restored.segments[1].start.inSeconds, 8400);
    expect(restored.outputFilePath, isNull);
  });

  test('DownloadTask without segments serializes correctly', () {
    final task = DownloadTask(
      id: '456',
      url: 'https://youtube.com/watch?v=xyz',
      title: 'Short Video',
      status: TaskStatus.completed,
      outputFilePath: '/path/to/short.opus',
    );
    final json = task.toJson();
    final restored = DownloadTask.fromJson(json);
    expect(restored.id, '456');
    expect(restored.outputFilePath, '/path/to/short.opus');
    expect(restored.segments, isEmpty);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/download_task_test.dart`
Expected: FAIL — `SegmentInfo` and new fields not defined

- [ ] **Step 3: Write implementation**

Replace entire contents of `lib/models/download_task.dart` with:

```dart
enum TaskStatus {
  fetchingInfo,
  downloading,
  splitting,
  converting,
  completed,
  error,
}

class SegmentInfo {
  final int index;
  final Duration start;
  final Duration end;
  final Duration duration;
  final String filePath;

  SegmentInfo({
    required this.index,
    required this.start,
    required this.end,
    required this.duration,
    required this.filePath,
  });

  Map<String, dynamic> toJson() => {
        'index': index,
        'startSeconds': start.inSeconds,
        'endSeconds': end.inSeconds,
        'filePath': filePath,
      };

  factory SegmentInfo.fromJson(Map<String, dynamic> json) {
    final startSec = json['startSeconds'] as int;
    final endSec = json['endSeconds'] as int;
    return SegmentInfo(
      index: json['index'] as int,
      start: Duration(seconds: startSec),
      end: Duration(seconds: endSec),
      duration: Duration(seconds: endSec - startSec),
      filePath: json['filePath'] as String,
    );
  }
}

class DownloadTask {
  final String id;
  final String url;
  String title;
  String author;
  Duration? duration;
  TaskStatus status;
  double progress;
  String? sourceFormat;
  String? outputFilePath;
  String? errorMessage;
  bool needsConversion;
  List<SegmentInfo> segments;

  DownloadTask({
    required this.id,
    required this.url,
    this.title = '',
    this.author = '',
    this.duration,
    this.status = TaskStatus.fetchingInfo,
    this.progress = 0,
    this.sourceFormat,
    this.outputFilePath,
    this.errorMessage,
    this.needsConversion = false,
    this.segments = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'title': title,
        'author': author,
        'durationSeconds': duration?.inSeconds,
        'status': status.name,
        'outputFilePath': outputFilePath,
        'errorMessage': errorMessage,
        'segments': segments.map((s) => s.toJson()).toList(),
      };

  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
        id: json['id'] as String,
        url: json['url'] as String,
        title: json['title'] as String? ?? '',
        author: json['author'] as String? ?? '',
        duration: json['durationSeconds'] != null
            ? Duration(seconds: json['durationSeconds'] as int)
            : null,
        status: TaskStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => TaskStatus.completed,
        ),
        outputFilePath: json['outputFilePath'] as String?,
        segments: (json['segments'] as List<dynamic>?)
                ?.map((s) => SegmentInfo.fromJson(s as Map<String, dynamic>))
                .toList() ??
            [],
      );
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/download_task_test.dart`
Expected: All 3 tests PASS

- [ ] **Step 5: Commit**

```bash
git add lib/models/download_task.dart test/download_task_test.dart
git commit -m "feat: add SegmentInfo model, splitting status, JSON serialization to DownloadTask"
```

---

### Task 2: AudioSplitter Service — Segment Calculation

**Files:**
- Create: `lib/services/audio_splitter.dart`
- Create: `test/audio_splitter_test.dart`

This task implements the pure logic (segment boundary calculation) first, then the CLI wrappers (ffprobe/ffmpeg).

- [ ] **Step 1: Write the failing test**

Create `test/audio_splitter_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:yt_audio_downloader/services/audio_splitter.dart';

void main() {
  late AudioSplitter splitter;

  setUp(() {
    splitter = AudioSplitter();
  });

  test('audio under threshold returns empty segments', () {
    final segments = splitter.calculateSegments(
      totalDuration: Duration(hours: 2),
    );
    expect(segments, isEmpty);
  });

  test('audio at exact threshold returns empty segments', () {
    final segments = splitter.calculateSegments(
      totalDuration: Duration(hours: 2, minutes: 30),
    );
    expect(segments, isEmpty);
  });

  test('audio just over threshold splits into 2 segments', () {
    final segments = splitter.calculateSegments(
      totalDuration: Duration(hours: 2, minutes: 31),
    );
    expect(segments.length, 2);
    // Part 1: 0 -> 2:30
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(hours: 2, minutes: 30));
    // Part 2: 2:20 -> 2:31
    expect(segments[1].start, Duration(hours: 2, minutes: 20));
    expect(segments[1].end, Duration(hours: 2, minutes: 31));
  });

  test('4h12m audio splits into 2 segments with 10min overlap', () {
    final total = Duration(hours: 4, minutes: 12, seconds: 30);
    final segments = splitter.calculateSegments(totalDuration: total);

    expect(segments.length, 2);
    // Part 1: 0 -> 2:30:00
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(hours: 2, minutes: 30));
    // Part 2: 2:20:00 -> 4:12:30
    expect(segments[1].start, Duration(hours: 2, minutes: 20));
    expect(segments[1].end, total);
  });

  test('very long audio (7h) splits into 3 segments', () {
    final total = Duration(hours: 7);
    final segments = splitter.calculateSegments(totalDuration: total);

    expect(segments.length, 3);
    // Part 1: 0 -> 2:30
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(hours: 2, minutes: 30));
    // Part 2: 2:20 -> 4:50
    expect(segments[1].start, Duration(hours: 2, minutes: 20));
    expect(segments[1].end, Duration(hours: 4, minutes: 50));
    // Part 3: 4:40 -> 7:00
    expect(segments[2].start, Duration(hours: 4, minutes: 40));
    expect(segments[2].end, Duration(hours: 7));
  });

  test('custom maxSegment and overlap work', () {
    final segments = splitter.calculateSegments(
      totalDuration: Duration(minutes: 25),
      maxSegment: Duration(minutes: 10),
      overlap: Duration(minutes: 2),
    );
    expect(segments.length, 3);
    // Part 1: 0 -> 10:00
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(minutes: 10));
    // Part 2: 8:00 -> 18:00
    expect(segments[1].start, Duration(minutes: 8));
    expect(segments[1].end, Duration(minutes: 18));
    // Part 3: 16:00 -> 25:00
    expect(segments[2].start, Duration(minutes: 16));
    expect(segments[2].end, Duration(minutes: 25));
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/audio_splitter_test.dart`
Expected: FAIL — `AudioSplitter` not defined

- [ ] **Step 3: Write implementation**

Create `lib/services/audio_splitter.dart`:

```dart
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/download_task.dart';

class AudioSplitter {
  static const _defaultMaxSegment = Duration(seconds: 9000); // 2h30m
  static const _defaultOverlap = Duration(seconds: 600); // 10min

  String get _ffmpeg => Platform.isWindows ? 'ffmpeg.exe' : 'ffmpeg';
  String get _ffprobe => Platform.isWindows ? 'ffprobe.exe' : 'ffprobe';

  Map<String, String> _envWithPaths() {
    final env = Map<String, String>.from(Platform.environment);
    if (Platform.isWindows) {
      final extra = [
        '${Platform.environment['LOCALAPPDATA']}\\Microsoft\\WinGet\\Links',
      ];
      final currentPath = env['PATH'] ?? '';
      env['PATH'] = '$currentPath;${extra.join(';')}';
    }
    return env;
  }

  /// Returns empty list if no split needed.
  List<({Duration start, Duration end})> calculateSegments({
    required Duration totalDuration,
    Duration maxSegment = _defaultMaxSegment,
    Duration overlap = _defaultOverlap,
  }) {
    if (totalDuration <= maxSegment) return [];

    final segments = <({Duration start, Duration end})>[];
    var start = Duration.zero;

    while (start < totalDuration) {
      final end = Duration(
        milliseconds: (start + maxSegment).inMilliseconds
            .clamp(0, totalDuration.inMilliseconds),
      );
      segments.add((start: start, end: end));
      start = end - overlap;
    }

    return segments;
  }

  /// Detect audio file duration using ffprobe.
  Future<Duration> getDuration(String filePath) async {
    final result = await Process.run(
      _ffprobe,
      [
        '-v', 'error',
        '-show_entries', 'format=duration',
        '-of', 'default=noprint_wrappers=1:nokey=1',
        filePath,
      ],
      environment: _envWithPaths(),
    );

    if (result.exitCode != 0) {
      throw Exception('ffprobe failed: ${result.stderr}');
    }

    final seconds = double.parse((result.stdout as String).trim());
    return Duration(milliseconds: (seconds * 1000).round());
  }

  /// Split audio file into overlapping segments. Returns SegmentInfo list.
  /// Deletes original file after successful split.
  Future<List<SegmentInfo>> split({
    required String inputPath,
    required String baseName,
    Duration maxSegment = _defaultMaxSegment,
    Duration overlap = _defaultOverlap,
  }) async {
    final totalDuration = await getDuration(inputPath);
    final boundaries = calculateSegments(
      totalDuration: totalDuration,
      maxSegment: maxSegment,
      overlap: overlap,
    );

    if (boundaries.isEmpty) return [];

    final dir = p.dirname(inputPath);
    final segments = <SegmentInfo>[];

    for (var i = 0; i < boundaries.length; i++) {
      final b = boundaries[i];
      final outputPath = p.join(dir, '${baseName}_Part${i + 1}.opus');

      final result = await Process.run(
        _ffmpeg,
        [
          '-i', inputPath,
          '-ss', _formatDuration(b.start),
          '-to', _formatDuration(b.end),
          '-c', 'copy',
          '-y',
          outputPath,
        ],
        environment: _envWithPaths(),
      );

      if (result.exitCode != 0) {
        throw Exception('ffmpeg split failed for part ${i + 1}: ${result.stderr}');
      }

      segments.add(SegmentInfo(
        index: i + 1,
        start: b.start,
        end: b.end,
        duration: b.end - b.start,
        filePath: outputPath,
      ));
    }

    File(inputPath).deleteSync();

    return segments;
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/audio_splitter_test.dart`
Expected: All 6 tests PASS

- [ ] **Step 5: Commit**

```bash
git add lib/services/audio_splitter.dart test/audio_splitter_test.dart
git commit -m "feat: add AudioSplitter service with segment boundary calculation"
```

---

### Task 3: HistoryService

**Files:**
- Create: `lib/services/history_service.dart`

No test file for this — it's a thin wrapper over file I/O with no logic worth unit testing. The serialization is already tested in Task 1.

- [ ] **Step 1: Write implementation**

Create `lib/services/history_service.dart`:

```dart
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/download_task.dart';

class HistoryService {
  String? _filePath;

  Future<String> get _historyPath async {
    if (_filePath != null) return _filePath!;
    final dir = await _getOutputDirectory();
    _filePath = p.join(dir, 'history.json');
    return _filePath!;
  }

  Future<String> _getOutputDirectory() async {
    if (Platform.isAndroid) {
      final dir = await getExternalStorageDirectory();
      final outputDir = p.join(dir!.path, 'YTAudio');
      await Directory(outputDir).create(recursive: true);
      return outputDir;
    } else {
      final dir = await getApplicationDocumentsDirectory();
      final outputDir = p.join(dir.path, 'YTAudio');
      await Directory(outputDir).create(recursive: true);
      return outputDir;
    }
  }

  Future<List<DownloadTask>> load() async {
    final path = await _historyPath;
    final file = File(path);
    if (!file.existsSync()) return [];

    final content = await file.readAsString(encoding: utf8);
    if (content.trim().isEmpty) return [];

    final List<dynamic> jsonList = jsonDecode(content) as List<dynamic>;
    return jsonList
        .map((j) => DownloadTask.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  Future<void> append(DownloadTask task) async {
    final path = await _historyPath;
    final file = File(path);

    List<dynamic> existing = [];
    if (file.existsSync()) {
      final content = await file.readAsString(encoding: utf8);
      if (content.trim().isNotEmpty) {
        existing = jsonDecode(content) as List<dynamic>;
      }
    }

    existing.add(task.toJson());
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(existing),
      encoding: utf8,
    );
  }
}
```

- [ ] **Step 2: Commit**

```bash
git add lib/services/history_service.dart
git commit -m "feat: add HistoryService for JSON-based download history persistence"
```

---

### Task 4: DownloadTaskCard UI Updates

**Files:**
- Modify: `lib/widgets/download_task_card.dart`

- [ ] **Step 1: Update the card to show segments and splitting status**

Replace entire contents of `lib/widgets/download_task_card.dart` with:

```dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/download_task.dart';

class DownloadTaskCard extends StatelessWidget {
  final DownloadTask task;

  const DownloadTaskCard({super.key, required this.task});

  void _openFileLocation(String filePath) {
    final dir = p.dirname(filePath);
    if (Platform.isWindows) {
      Process.run('explorer', [dir]);
    } else if (Platform.isAndroid) {
      // On Android, the directory is in app-specific storage
    } else if (Platform.isMacOS) {
      Process.run('open', [dir]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [dir]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasSegments = task.segments.isNotEmpty;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Title + status badge
            Row(
              children: [
                Expanded(
                  child: Text(
                    task.title.isNotEmpty ? task.title : task.url,
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                _StatusBadge(status: task.status),
              ],
            ),
            // Row 2: Author + duration
            if (task.author.isNotEmpty || task.duration != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _buildSubtitle(hasSegments: hasSegments),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            // Row 3: Format info
            if (task.sourceFormat != null && !hasSegments)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Format: ${task.sourceFormat}${task.needsConversion ? ' → OPUS' : ' (OPUS)'}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            // Splitting progress
            if (task.status == TaskStatus.splitting)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LinearProgressIndicator(),
                    const SizedBox(height: 4),
                    Text(
                      'Splitting audio into segments...',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            // Download/converting progress (existing)
            if (task.status == TaskStatus.downloading ||
                task.status == TaskStatus.converting)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(
                      value: task.progress < 0 ? null : task.progress,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      task.status == TaskStatus.downloading
                          ? 'Downloading... ${(task.progress * 100).toStringAsFixed(0)}%'
                          : 'Converting to OPUS...',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            // Segments list (split completed)
            if (hasSegments)
              ...task.segments.map((seg) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest
                            .withOpacity(0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border(
                          left: BorderSide(
                            color: colorScheme.primary,
                            width: 3,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Part ${seg.index}',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _formatDuration(seg.duration),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  seg.filePath,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton.outlined(
                            icon: const Icon(Icons.folder_open, size: 20),
                            tooltip: 'Open folder',
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: () =>
                                _openFileLocation(seg.filePath),
                          ),
                        ],
                      ),
                    ),
                  )),
            // Single file completed (no split)
            if (task.status == TaskStatus.completed &&
                task.outputFilePath != null &&
                !hasSegments)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(Icons.check_circle,
                        size: 16, color: colorScheme.primary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        task.outputFilePath!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton.outlined(
                      icon: const Icon(Icons.folder_open, size: 20),
                      tooltip: 'Open folder',
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: () =>
                          _openFileLocation(task.outputFilePath!),
                    ),
                  ],
                ),
              ),
            // Error message
            if (task.status == TaskStatus.error && task.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  task.errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _buildSubtitle({bool hasSegments = false}) {
    final parts = <String>[];
    if (task.author.isNotEmpty) parts.add(task.author);
    if (task.duration != null) {
      parts.add(_formatDuration(task.duration!));
    }
    if (hasSegments) {
      parts.add(
          'Split into ${task.segments.length} segments (10min overlap)');
    }
    return parts.join(' · ');
  }

  String _formatDuration(Duration d) {
    if (d.inHours > 0) {
      return '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    }
    return '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  }
}

class _StatusBadge extends StatelessWidget {
  final TaskStatus status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      TaskStatus.fetchingInfo => ('Loading', Colors.blue),
      TaskStatus.downloading => ('Downloading', Colors.orange),
      TaskStatus.splitting => ('Splitting', Colors.purple),
      TaskStatus.converting => ('Converting', Colors.purple),
      TaskStatus.completed => ('Done', Colors.green),
      TaskStatus.error => ('Error', Colors.red),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Run static analysis**

Run: `flutter analyze`
Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/widgets/download_task_card.dart
git commit -m "feat: update DownloadTaskCard to show segments and splitting status"
```

---

### Task 5: HomeScreen Integration

**Files:**
- Modify: `lib/screens/home_screen.dart`

This is the main wiring task. Changes:
1. Add `AudioSplitter` and `HistoryService` instances
2. Load history on init
3. After download completes, check duration and split if needed
4. Save to history on completion

- [ ] **Step 1: Update HomeScreen**

Replace entire contents of `lib/screens/home_screen.dart` with:

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/download_task.dart';
import '../services/audio_splitter.dart';
import '../services/audio_converter.dart';
import '../services/history_service.dart';
import '../services/youtube_service.dart';
import '../widgets/download_task_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _urlController = TextEditingController();
  final Map<String, DownloadTask> _tasks = {};
  bool _isProcessing = false;
  bool _historyLoaded = false;

  final _youtubeService = YoutubeService();
  final _audioConverter = AudioConverter();
  final _audioSplitter = AudioSplitter();
  final _historyService = HistoryService();

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final history = await _historyService.load();
    setState(() {
      for (final task in history) {
        _tasks[task.id] = task;
      }
      _historyLoaded = true;
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _startDownload() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;

    final taskId = DateTime.now().millisecondsSinceEpoch.toString();
    final task = DownloadTask(id: taskId, url: url);

    setState(() {
      _tasks[taskId] = task;
      _isProcessing = true;
    });

    _urlController.clear();

    try {
      // Step 1: Fetch video info
      _updateTask(taskId, status: TaskStatus.fetchingInfo);
      final video = await _youtubeService.fetchVideoInfo(url);

      _updateTask(
        taskId,
        title: video.title,
        author: video.author,
        duration: video.duration,
      );

      // Step 2: Download audio as OPUS
      _updateTask(taskId, status: TaskStatus.downloading, progress: 0);
      final opusPath = await _youtubeService.downloadAudioAsOpus(
        url,
        video.title,
        onProgress: (p) => _updateTask(taskId, progress: p),
      );

      // Step 3: Check duration and split if needed
      final duration = await _audioSplitter.getDuration(opusPath);
      _updateTask(taskId, duration: duration);

      final segments = _audioSplitter.calculateSegments(
        totalDuration: duration,
      );

      if (segments.isNotEmpty) {
        // Need to split
        _updateTask(taskId, status: TaskStatus.splitting);

        final sanitizedTitle = _sanitizeFilename(video.title);
        final segResults = await _audioSplitter.split(
          inputPath: opusPath,
          baseName: sanitizedTitle,
        );

        _updateTask(
          taskId,
          status: TaskStatus.completed,
          progress: 1,
          sourceFormat: 'OPUS',
          segments: segResults,
        );
      } else {
        // No split needed
        _updateTask(
          taskId,
          status: TaskStatus.completed,
          progress: 1,
          sourceFormat: 'OPUS',
          outputFilePath: opusPath,
        );
      }

      // Step 4: Save to history
      await _historyService.append(_tasks[taskId]!);
    } catch (e) {
      _updateTask(
        taskId,
        status: TaskStatus.error,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  void _updateTask(
    String id, {
    String? title,
    String? author,
    Duration? duration,
    TaskStatus? status,
    double? progress,
    String? sourceFormat,
    bool? needsConversion,
    String? outputFilePath,
    String? errorMessage,
    List<SegmentInfo>? segments,
  }) {
    setState(() {
      final task = _tasks[id];
      if (task == null) return;
      if (title != null) task.title = title;
      if (author != null) task.author = author;
      if (duration != null) task.duration = duration;
      if (status != null) task.status = status;
      if (progress != null) task.progress = progress;
      if (sourceFormat != null) task.sourceFormat = sourceFormat;
      if (needsConversion != null) task.needsConversion = needsConversion;
      if (outputFilePath != null) task.outputFilePath = outputFilePath;
      if (errorMessage != null) task.errorMessage = errorMessage;
      if (segments != null) task.segments = segments;
    });
  }

  String _sanitizeFilename(String name) {
    return name
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      _urlController.text = data!.text!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final taskList = _tasks.values.toList().reversed.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('YT Audio Downloader'),
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _urlController,
                    decoration: InputDecoration(
                      hintText: 'Paste YouTube URL here...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      prefixIcon: const Icon(Icons.link),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.content_paste),
                        onPressed: _pasteFromClipboard,
                        tooltip: 'Paste',
                      ),
                    ),
                    onSubmitted: (_) => _startDownload(),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _isProcessing ? null : _startDownload,
                  icon: _isProcessing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download),
                  label: const Text('Download'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: !_historyLoaded
                ? const Center(child: CircularProgressIndicator())
                : taskList.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.audio_file_outlined,
                              size: 64,
                              color: Theme.of(context)
                                  .colorScheme
                                  .outline
                                  .withOpacity(0.5),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Paste a YouTube URL to download audio',
                              style:
                                  Theme.of(context).textTheme.bodyLarge?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(top: 8, bottom: 16),
                        itemCount: taskList.length,
                        itemBuilder: (context, index) =>
                            DownloadTaskCard(task: taskList[index]),
                      ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 2: Run static analysis**

Run: `flutter analyze`
Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/screens/home_screen.dart
git commit -m "feat: integrate audio splitting and history persistence into HomeScreen"
```

---

### Task 6: Clean Up Broken Test

**Files:**
- Delete content: `test/widget_test.dart`

- [ ] **Step 1: Remove the broken default template test**

Delete `test/widget_test.dart` — it references `MyApp` and a counter that don't exist in this project.

```bash
rm test/widget_test.dart
```

- [ ] **Step 2: Run all remaining tests**

Run: `flutter test`
Expected: All tests pass (download_task_test.dart + audio_splitter_test.dart)

- [ ] **Step 3: Commit**

```bash
git add -u test/widget_test.dart
git commit -m "chore: remove broken default Flutter widget test"
```

---

### Task 7: Manual Verification

- [ ] **Step 1: Run the app**

Run: `flutter run -d windows`

- [ ] **Step 2: Test short video (< 2h30m)**

1. Paste a short YouTube URL (any video under 2h30m)
2. Click Download
3. Verify: task card shows single file, no segments, status "Done"

- [ ] **Step 3: Test long video (> 2h30m)**

1. Paste a long YouTube URL (e.g., a 3+ hour lecture/podcast)
2. Click Download
3. Verify: download completes, then status changes to "Splitting"
4. Verify: card shows multiple Part N segments with durations and file paths
5. Click "Open folder" on each segment to verify files exist

- [ ] **Step 4: Test history persistence**

1. Close the app
2. Reopen the app
3. Verify: previously downloaded tasks appear in the list with all metadata
