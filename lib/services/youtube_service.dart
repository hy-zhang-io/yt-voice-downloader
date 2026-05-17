import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class VideoInfo {
  final String title;
  final String author;
  final Duration? duration;
  final String id;

  VideoInfo({
    required this.title,
    required this.author,
    this.duration,
    required this.id,
  });
}

class YoutubeService {
  String get _ytdlp => Platform.isWindows ? 'yt-dlp.exe' : 'yt-dlp';

  Map<String, String> _envWithPaths() {
    final env = Map<String, String>.from(Platform.environment);
    if (Platform.isWindows) {
      final extra = [
        '${Platform.environment['USERPROFILE']}\\.local\\bin',
        '${Platform.environment['LOCALAPPDATA']}\\Microsoft\\WinGet\\Links',
      ];
      final currentPath = env['PATH'] ?? '';
      env['PATH'] = '$currentPath;${extra.join(';')}';
    }
    return env;
  }

  /// Get video metadata using yt-dlp.
  Future<VideoInfo> fetchVideoInfo(String url) async {
    final result = await Process.run(
      _ytdlp,
      ['--dump-json', '--no-download', url],
      environment: _envWithPaths(),
    );

    if (result.exitCode != 0) {
      throw Exception('Failed to fetch video info: ${result.stderr}');
    }

    final json = jsonDecode(result.stdout) as Map<String, dynamic>;
    final durationSeconds = json['duration'] as num?;
    return VideoInfo(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Unknown',
      author: json['uploader'] as String? ?? json['channel'] as String? ?? '',
      duration: durationSeconds != null
          ? Duration(seconds: durationSeconds.round())
          : null,
    );
  }

  /// Download best audio and convert to OPUS using yt-dlp + ffmpeg.
  Future<String> downloadAudioAsOpus(
    String url,
    String videoTitle, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await _getOutputDirectory();
    final sanitizedTitle = _sanitizeFilename(videoTitle);
    final outputPath = p.join(dir, '$sanitizedTitle.opus');

    final args = [
      '-f', 'bestaudio/best',
      '-x',
      '--audio-format', 'opus',
      '--audio-quality', '128K',
      '-o', outputPath,
      '--newline',
      url,
    ];

    final process = await Process.start(
      _ytdlp,
      args,
      environment: _envWithPaths(),
    );

    String stderrBuffer = '';
    process.stderr.transform(systemEncoding.decoder).listen((data) {
      stderrBuffer += data;
    });

    process.stdout.transform(systemEncoding.decoder).listen((data) {
      final lines = data.split('\n');
      for (final line in lines) {
        final match = RegExp(r'(\d+\.\d+)%').firstMatch(line);
        if (match != null) {
          final percent = double.parse(match.group(1)!) / 100;
          onProgress?.call(percent.clamp(0.0, 1.0));
        }
      }
    });

    final exitCode = await process.exitCode;
    if (exitCode != 0) {
      throw Exception('Download failed: $stderrBuffer');
    }

    // Verify the file exists
    if (!File(outputPath).existsSync()) {
      // yt-dlp might have saved with a different name, scan the directory
      final files = Directory(dir).listSync();
      final matching = files.where(
        (f) => p.basenameWithoutExtension(f.path) == sanitizedTitle,
      );
      if (matching.isNotEmpty) {
        return matching.last.path;
      }
      throw Exception('Output file not found: $outputPath');
    }

    return outputPath;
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

  String _sanitizeFilename(String name) {
    return name
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
