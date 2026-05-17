import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/download_task.dart';
import '../services/audio_converter.dart';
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

  final _youtubeService = YoutubeService();
  final _audioConverter = AudioConverter();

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

      // Step 2: Download audio as OPUS (yt-dlp handles format selection + conversion)
      _updateTask(taskId, status: TaskStatus.downloading, progress: 0);
      final opusPath = await _youtubeService.downloadAudioAsOpus(
        url,
        video.title,
        onProgress: (p) => _updateTask(taskId, progress: p),
      );

      _updateTask(
        taskId,
        status: TaskStatus.completed,
        progress: 1,
        sourceFormat: 'OPUS',
        outputFilePath: opusPath,
      );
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
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      _urlController.text = data!.text!;
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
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
            child: taskList.isEmpty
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
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color:
                                    Theme.of(context).colorScheme.onSurfaceVariant,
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
