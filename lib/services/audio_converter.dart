import 'dart:io';

import 'package:path/path.dart' as p;

class AudioConverter {
  String get _ffmpeg => Platform.isWindows ? 'ffmpeg.exe' : 'ffmpeg';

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

  Future<String> convertToOpus(
    String inputPath,
    String outputDir, {
    int bitrate = 128,
    void Function(double progress)? onProgress,
  }) async {
    final baseName = p.basenameWithoutExtension(inputPath);
    final outputPath = p.join(outputDir, '$baseName.opus');

    final result = await Process.run(
      _ffmpeg,
      [
        '-i', inputPath,
        '-c:a', 'libopus',
        '-b:a', '${bitrate}k',
        '-vn',
        '-y',
        outputPath,
      ],
      environment: _envWithPaths(),
    );

    if (result.exitCode != 0) {
      throw Exception('FFmpeg conversion failed.\n${result.stderr}');
    }

    if (File(inputPath).existsSync()) {
      File(inputPath).deleteSync();
    }

    onProgress?.call(1.0);
    return outputPath;
  }
}
