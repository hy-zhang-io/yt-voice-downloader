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
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(hours: 2, minutes: 30));
    expect(segments[1].start, Duration(hours: 2, minutes: 20));
    expect(segments[1].end, Duration(hours: 2, minutes: 31));
  });

  test('4h12m audio splits into 2 segments with 10min overlap', () {
    final total = Duration(hours: 4, minutes: 12, seconds: 30);
    final segments = splitter.calculateSegments(totalDuration: total);

    expect(segments.length, 2);
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(hours: 2, minutes: 30));
    expect(segments[1].start, Duration(hours: 2, minutes: 20));
    expect(segments[1].end, total);
  });

  test('very long audio (7h) splits into 3 segments', () {
    final total = Duration(hours: 7);
    final segments = splitter.calculateSegments(totalDuration: total);

    expect(segments.length, 3);
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(hours: 2, minutes: 30));
    expect(segments[1].start, Duration(hours: 2, minutes: 20));
    expect(segments[1].end, Duration(hours: 4, minutes: 50));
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
    expect(segments[0].start, Duration.zero);
    expect(segments[0].end, Duration(minutes: 10));
    expect(segments[1].start, Duration(minutes: 8));
    expect(segments[1].end, Duration(minutes: 18));
    expect(segments[2].start, Duration(minutes: 16));
    expect(segments[2].end, Duration(minutes: 25));
  });
}
