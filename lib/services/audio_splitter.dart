import 'dart:io';

import 'package:path/path.dart' as p;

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
