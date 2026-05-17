enum TaskStatus {
  fetchingInfo,
  downloading,
  converting,
  completed,
  error,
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
  });
}
