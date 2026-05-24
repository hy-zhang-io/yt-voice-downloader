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
                  _buildSubtitle(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            // Row 3: Format info
            if (task.sourceFormat != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Format: ${task.sourceFormat}${task.needsConversion ? ' → OPUS' : ' (OPUS)'}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            // Row 4: Progress bar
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
            // Row 5: Completed info + Open folder button
            if (task.status == TaskStatus.completed && task.outputFilePath != null)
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
                      onPressed: () => _openFileLocation(task.outputFilePath!),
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

  String _buildSubtitle() {
    final parts = <String>[];
    if (task.author.isNotEmpty) parts.add(task.author);
    if (task.duration != null) {
      final d = task.duration!;
      if (d.inHours > 0) {
        parts.add('${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}');
      } else {
        parts.add('${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}');
      }
    }
    return parts.join(' · ');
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
      TaskStatus.converting => ('Converting', Colors.purple),
      TaskStatus.completed => ('Done', Colors.green),
      TaskStatus.splitting => ('Splitting', Colors.teal),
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
