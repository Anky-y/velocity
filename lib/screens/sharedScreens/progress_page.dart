import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/data/conversion_format_registry.dart';
import 'package:velocity/models/file_operation_model.dart';
import 'package:velocity/models/operation_failure.dart';
import 'package:velocity/models/compression_outcome.dart';
import 'package:velocity/models/operation_cancellation.dart';

class ConversionProgressPage extends StatefulWidget {
  final List<FileOperationItem> operations;
  final Future<File> Function(
    FileOperationItem operation,
    void Function(double progress) onProgress,
    OperationCancellationToken cancellationToken,
  )
  executeOperation;
  final String title;
  final String cancelButtonLabel;
  final Widget Function(List<FileOperationItem> operations)
  completedPageBuilder;

  const ConversionProgressPage({
    super.key,
    required this.operations,
    required this.executeOperation,
    required this.completedPageBuilder,
    this.title = 'Processing',
    this.cancelButtonLabel = 'Cancel Operation',
  });

  @override
  State<ConversionProgressPage> createState() => _ConversionProgressPageState();
}

class _ConversionProgressPageState extends State<ConversionProgressPage> {
  static const Color _accent = Color(0xFF64FFDA);
  static const Color _background = Color(0xFF121315);
  static const Color _surface = Color(0xFF1E2024);
  final OperationCancellationToken _cancellationToken =
      OperationCancellationToken();

  bool _isCancelling = false;
  bool _wasCancelled = false;

  void _requestCancellation() {
    if (_isCancelling) return;

    setState(() {
      _isCancelling = true;
    });

    _cancellationToken.cancel();
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runOperationPipeline();
    });
  }

  int get _completedCount => widget.operations
      .where(
        (operation) =>
            operation.status == ConversionStatus.done ||
            operation.status == ConversionStatus.failed,
      )
      .length;

  int get _successfulCount => widget.operations
      .where((operation) => operation.status == ConversionStatus.done)
      .length;

  int get _failedCount => widget.operations
      .where((operation) => operation.status == ConversionStatus.failed)
      .length;

  double get _overallProgress {
    if (widget.operations.isEmpty) return 0;

    final total = widget.operations.fold<double>(
      0,
      (sum, operation) => sum + operation.progress.clamp(0.0, 1.0).toDouble(),
    );
    return total / widget.operations.length;
  }

  FileOperationItem? get _currentOperation {
    for (final operation in widget.operations) {
      if (operation.status == ConversionStatus.processing) {
        return operation;
      }
    }

    return null;
  }

  Future<void> _runOperationPipeline() async {
    for (final operation in widget.operations) {
      if (_cancellationToken.isCancelled) {
        _wasCancelled = true;
        break;
      }

      if (!operation.isReady || operation.file.path == null) {
        debugPrint('Skipping operation: ${operation.file.name}');
        continue;
      }

      if (!mounted) return;

      setState(() {
        operation.status = ConversionStatus.processing;
        operation.progress = 0;
        operation.failure = null;
        operation.compressionOutcome = null;
      });

      try {
        final outputFile = await widget.executeOperation(operation, (
          progressValue,
        ) {
          if (!mounted || _cancellationToken.isCancelled) return;

          setState(() {
            operation.progress = progressValue.clamp(0.0, 1.0).toDouble();
          });
        }, _cancellationToken);

        if (!await outputFile.exists()) {
          throw const OperationFailureException(
            OperationFailure(
              category: OperationFailureCategory.output,
              code: 'progress_output_missing',
              message: 'The processed file could not be found.',
            ),
          );
        }

        final outputSize = await outputFile.length();

        if (outputSize <= 0) {
          throw const OperationFailureException(
            OperationFailure(
              category: OperationFailureCategory.output,
              code: 'progress_output_empty',
              message: 'The processed file is empty.',
            ),
          );
        }

        if (!mounted) return;

        setState(() {
          operation.file = PlatformFile(
            path: outputFile.path,
            name: p.basename(outputFile.path),
            size: outputSize,
            bytes: null,
          );

          operation.status = ConversionStatus.done;
          operation.progress = 1;
        });
      } on OperationCancelledException {
        _wasCancelled = true;

        if (!mounted) return;

        setState(() {
          operation.status = ConversionStatus.pending;
          operation.progress = 0;
          operation.failure = null;
          operation.compressionOutcome = null;
        });

        break;
      } catch (error, stackTrace) {
        if (_cancellationToken.isCancelled) {
          _wasCancelled = true;

          if (!mounted) return;

          setState(() {
            operation.status = ConversionStatus.pending;
            operation.progress = 0;
            operation.failure = null;
            operation.compressionOutcome = null;
          });

          break;
        }

        final failure = OperationFailure.fromException(error);

        debugPrint('Operation failed: ${operation.file.name}');
        debugPrint('Failure code: ${failure.code}');
        debugPrint('Failure category: ${failure.category.label}');
        debugPrint('Technical details: ${failure.technicalDetails ?? error}');
        debugPrint('$stackTrace');

        if (!mounted) return;

        setState(() {
          operation.status = ConversionStatus.failed;
          operation.progress = 1;
          operation.failure = failure;
        });
      }
    }

    if (!mounted) return;

    if (!_wasCancelled) {
      await Future.delayed(const Duration(milliseconds: 500));
    }

    if (!mounted) return;

    final finishedOperations = widget.operations
        .where(
          (operation) =>
              operation.status == ConversionStatus.done ||
              operation.status == ConversionStatus.failed,
        )
        .toList();

    if (_wasCancelled && finishedOperations.isEmpty) {
      Navigator.pop(context);
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => widget.completedPageBuilder(finishedOperations),
      ),
    );
  }

  Color _statusColor(ConversionStatus status) {
    switch (status) {
      case ConversionStatus.done:
        return _accent;
      case ConversionStatus.failed:
        return Colors.redAccent;
      case ConversionStatus.processing:
        return Colors.blueAccent;
      case ConversionStatus.pending:
        return Colors.grey;
    }
  }

  IconData _statusIcon(ConversionStatus status) {
    switch (status) {
      case ConversionStatus.done:
        return Icons.check_circle_rounded;
      case ConversionStatus.failed:
        return Icons.error_rounded;
      case ConversionStatus.processing:
        return Icons.sync_rounded;
      case ConversionStatus.pending:
        return Icons.schedule_rounded;
    }
  }

  String _statusLabel(FileOperationItem operation) {
    switch (operation.status) {
      case ConversionStatus.pending:
        return 'Waiting';
      case ConversionStatus.processing:
        return 'Processing · ${(operation.progress * 100).toInt()}%';
      case ConversionStatus.failed:
        return operation.failure?.message ?? 'Processing failed';
      case ConversionStatus.done:
        final outcome = operation.compressionOutcome;

        if (outcome?.status == CompressionOutcomeStatus.noSavings) {
          return 'No reduction · Original retained';
        }

        return 'Completed';
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Widget _buildCurrentOperationCard(FileOperationItem? operation) {
    if (operation == null) {
      return const SizedBox.shrink();
    }

    final isCompression = operation.isCompression;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.sync_rounded, color: _accent, size: 19),
              const SizedBox(width: 8),
              Text(
                isCompression ? 'COMPRESSING NOW' : 'PROCESSING NOW',
                style: const TextStyle(
                  color: _accent,
                  fontSize: 11,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Text(
                '${(operation.progress * 100).toInt()}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            operation.file.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '${operation.originalExtension.toUpperCase()} · '
            '${_formatSize(operation.file.size)}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: operation.progress,
              minHeight: 7,
              backgroundColor: Colors.white10,
              color: _accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueItem(FileOperationItem operation) {
    final statusColor = _statusColor(operation.status);
    final isProcessing = operation.status == ConversionStatus.processing;
    final isFailed = operation.status == ConversionStatus.failed;

    final mediaType = FormatRegistry.getMediaType(operation.originalExtension);

    final icon = switch (mediaType) {
      'image' => Icons.image_outlined,
      'audio' => Icons.audiotrack_rounded,
      'video' => Icons.video_collection_outlined,
      _ => Icons.description_outlined,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: isProcessing
            ? Border.all(color: _accent.withValues(alpha: 0.45))
            : Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white70, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      operation.file.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _statusLabel(operation),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isFailed ? Colors.redAccent : statusColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(_statusIcon(operation.status), color: statusColor, size: 21),
            ],
          ),
          if (isProcessing) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: operation.progress,
                minHeight: 4,
                backgroundColor: Colors.white10,
                color: _accent,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentOperation = _currentOperation;
    final totalFiles = widget.operations.length;
    final completedFiles = _completedCount;
    final allFinished = completedFiles == totalFiles && totalFiles > 0;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        foregroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 150,
                          width: 150,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox.expand(
                                child: CircularProgressIndicator(
                                  value: _overallProgress,
                                  strokeWidth: 8,
                                  strokeCap: StrokeCap.round,
                                  backgroundColor: Colors.white10,
                                  color: _accent,
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${(_overallProgress * 100).toInt()}%',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 34,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const Text(
                                    'OVERALL',
                                    style: TextStyle(
                                      color: Colors.white54,
                                      fontSize: 10,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          allFinished
                              ? 'Finishing up'
                              : currentOperation == null
                              ? 'Preparing your files'
                              : 'Working on your files',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$completedFiles of $totalFiles files completed',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _buildCount(
                              'Successful',
                              _successfulCount,
                              _accent,
                            ),
                            const SizedBox(width: 20),
                            _buildCount(
                              'Failed',
                              _failedCount,
                              Colors.redAccent,
                            ),
                            const SizedBox(width: 20),
                            _buildCount(
                              'Remaining',
                              totalFiles - completedFiles,
                              Colors.white70,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (currentOperation != null) ...[
                    _buildCurrentOperationCard(currentOperation),
                    const SizedBox(height: 22),
                  ],
                  Row(
                    children: [
                      const Text(
                        'FILE QUEUE',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '$totalFiles files',
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...widget.operations.map(
                    (operation) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildQueueItem(operation),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _isCancelling ? null : _requestCancellation,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    _isCancelling
                        ? 'Stopping safely...'
                        : widget.cancelButtonLabel,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCount(String label, int count, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              color: color,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
