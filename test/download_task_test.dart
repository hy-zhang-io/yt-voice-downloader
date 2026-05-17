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
