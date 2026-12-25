import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:velocity/models/file_operation_model.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/models/operation_failure.dart';

class ConversionProgressPage extends StatefulWidget {
  final List<FileOperationItem> operations;
  final Future<File> Function(
    FileOperationItem operation,
    void Function(double progress) onProgress,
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
    this.title = "Processing",
    this.cancelButtonLabel = "Cancel Operation",
  });

  @override
  State<ConversionProgressPage> createState() => _ConversionProgressPageState();
}

class _ConversionProgressPageState extends State<ConversionProgressPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runOperationPipeline();
    });
  }

  Future<void> _runOperationPipeline() async {
    for (var operation in widget.operations) {
      if (!operation.isReady || operation.file.path == null) {
        debugPrint(
          '⚠️ Skipping operation! isReady: ${operation.isReady}, path: ${operation.file.path}',
        );
        continue;
      }

      setState(() {
        operation.status = ConversionStatus.processing;
        operation.progress = 0.0;
        operation.failure = null;
      });

      try {
        final convertedFile = await widget.executeOperation(operation, (
          progressValue,
        ) {
          setState(() {
            operation.progress = progressValue;
          });
        });
        // Verify the compressed file exists and has size bytes
        final fileSize = await convertedFile.length();
        debugPrint(
          '✅ Compression successful! Output size: $fileSize bytes at ${convertedFile.path}',
        );

        setState(() {
          operation.file = PlatformFile(
            path: convertedFile.path,
            name: p.basename(convertedFile.path),
            size: convertedFile.lengthSync(),
            bytes: null,
          );
          operation.status = ConversionStatus.done;
          operation.progress = 1.0;
        });
      } catch (e, stackTrace) {
        final failure = OperationFailure.fromException(e);

        debugPrint('Operation failed: ${operation.file.name}');
        debugPrint('Failure code: ${failure.code}');
        debugPrint('Failure category: ${failure.category.label}');
        debugPrint('Technical details: ${failure.technicalDetails ?? e}');
        debugPrint('Stacktrace: $stackTrace');

        if (!mounted) return;

        setState(() {
          operation.status = ConversionStatus.failed;
          operation.progress = 1.0;
          operation.failure = failure;
        });
      }
    }

    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;

    final completelyFinishedOps = widget.operations
        .where(
          (op) =>
              op.status == ConversionStatus.done ||
              op.status == ConversionStatus.failed,
        )
        .toList();
    debugPrint(
      '🏁 Navigating to completed page with ${completelyFinishedOps.length} items.',
    );
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) =>
            widget.completedPageBuilder(completelyFinishedOps),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeOps = widget.operations.where((op) => op.isReady).toList();
    int totalFiles = activeOps.length;
    int completedFiles = activeOps
        .where(
          (op) =>
              op.status == ConversionStatus.done ||
              op.status == ConversionStatus.failed,
        )
        .length;

    double totalProgressSum = activeOps.fold(
      0.0,
      (sum, item) => sum + item.progress,
    );
    double overallProgress = totalFiles > 0
        ? (totalProgressSum / totalFiles)
        : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFF121315),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () {
                      for (var op in widget.operations) {
                        op.status = ConversionStatus.pending;
                        op.progress = 0.0;
                        op.failure = null;
                      }
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 40),
              Center(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      height: 180,
                      width: 180,
                      child: CircularProgressIndicator(
                        value: overallProgress,
                        strokeWidth: 8,
                        color: const Color(0xFF64FFDA),
                        backgroundColor: Colors.white10,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "${(overallProgress * 100).toInt()}%",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "$completedFiles of $totalFiles items",
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              const Center(
                child: Column(
                  children: [
                    Text(
                      "ESTIMATED TIME REMAINING",
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 11,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      "00:02:45",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              const Text(
                "PROCESSING QUEUE",
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 11,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: widget.operations.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = widget.operations[index];
                    final isProcessing =
                        item.status == ConversionStatus.processing;
                    final isFailed = item.status == ConversionStatus.failed;

                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E2024),
                        borderRadius: BorderRadius.circular(10),
                        border: isProcessing
                            ? Border.all(
                                color: const Color(
                                  0xFF64FFDA,
                                ).withValues(alpha: 0.4),
                                width: 1.5,
                              )
                            : null,
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(
                                  Icons.movie_creation_outlined,
                                  color: Colors.grey[400],
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.file.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.status == ConversionStatus.done
                                          ? "Done"
                                          : isFailed
                                          ? item.failure?.message ??
                                                "Couldn't process this file"
                                          : "to .${item.selectedTargetExtension ?? '???'}",
                                      style: TextStyle(
                                        color: isFailed
                                            ? Colors.redAccent
                                            : Colors.grey[500],
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (item.status == ConversionStatus.done)
                                const Icon(
                                  Icons.check_circle,
                                  color: Color(0xFF64FFDA),
                                  size: 22,
                                )
                              else if (isFailed)
                                const Icon(
                                  Icons.cancel_rounded,
                                  color: Colors.redAccent,
                                  size: 22,
                                )
                              else if (isProcessing)
                                Text(
                                  "${(item.progress * 100).toInt()}%",
                                  style: const TextStyle(
                                    color: Color(0xFF64FFDA),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              else
                                Icon(
                                  Icons.access_time,
                                  color: Colors.grey[700],
                                  size: 22,
                                ),
                            ],
                          ),
                          if (isProcessing) ...[
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: item.progress,
                                minHeight: 4,
                                color: const Color(0xFF64FFDA),
                                backgroundColor: Colors.white10,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () {
                  for (var op in widget.operations) {
                    op.status = ConversionStatus.pending;
                    op.progress = 0.0;
                  }
                  Navigator.pop(context);
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: BorderSide(color: Colors.grey[800]!),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  widget.cancelButtonLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
