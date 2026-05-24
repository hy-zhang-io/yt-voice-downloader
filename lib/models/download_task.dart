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
