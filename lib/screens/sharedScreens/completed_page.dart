import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:velocity/data/conversion_format_registry.dart';
import 'package:velocity/models/compression_outcome.dart';
import 'package:velocity/models/operation_failure.dart';
import 'package:velocity/services/recent_file_service.dart';
import 'package:velocity/models/file_operation_model.dart';
import 'package:velocity/models/recent_file_model.dart';
import 'package:velocity/services/media_store_service.dart';

class ConversionCompletedPage extends StatelessWidget {
  final List<FileOperationItem> operations;

  const ConversionCompletedPage({super.key, required this.operations});

  // --- MASS DOWNLOAD LOGIC ---
  Future<void> _downloadAllFiles(BuildContext context) async {
    try {
      int savedMediaCount = 0;
      final recentsService = RecentFilesService();

      for (final item in operations.where(
        (item) => item.status == ConversionStatus.done,
      )) {
        final srcExt = item.originalExtension;
        final targetExt = item.selectedTargetExtension ?? srcExt;
        final filePath = item.file.path;

        if (filePath == null) continue;

        final file = File(filePath);
        if (!await file.exists()) continue;

        // Save into the appropriate public location
        final result = await MediaStoreService.save(
          filePath: filePath,
          mediaType: FormatRegistry.getMediaType(targetExt),
        );

        final savedPath = result['uri'];
        final savedName = result['name'];
        debugPrint("Saved path: $savedPath");
        savedMediaCount++;

        await recentsService.addRecentFile(
          RecentFile(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            fileName: savedName,
            path: savedPath,
            timestamp: DateTime.now().millisecondsSinceEpoch,
            size: await file.length(),
            sourceExtension: srcExt,
            targetExtension: targetExt,
          ),
        );
      }

      if (context.mounted && savedMediaCount > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Successfully saved files to Velocity folder!"),
            backgroundColor: Color(0xFF64FFDA),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error saving files: $e"),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  // --- SYSTEM SHARE SHEET LOGIC ---
  void _shareAllFiles() {
    final filesToShare = operations
        .where(
          (op) => op.status == ConversionStatus.done && op.file.path != null,
        )
        .map((op) => XFile(op.file.path!))
        .toList();

    if (filesToShare.isNotEmpty) {
      SharePlus.instance.share(
        ShareParams(
          files: filesToShare,
          text: 'Check out my processed files from Velocity!',
        ),
      );
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      final kb = bytes / 1024;
      return '${kb.toStringAsFixed(kb < 10 ? 2 : 1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      final mb = bytes / (1024 * 1024);
      return '${mb.toStringAsFixed(mb < 10 ? 2 : 1)} MB';
    }

    final gb = bytes / (1024 * 1024 * 1024);
    return '${gb.toStringAsFixed(2)} GB';
  }

  Widget _buildSuccessfulFileRow(BuildContext context, FileOperationItem item) {
    final outcome = item.compressionOutcome;

    final originalSize = outcome?.originalSizeBytes ?? item.originalSize;
    final outputSize = outcome?.outputSizeBytes ?? item.file.size;

    String subtitle;
    String? resultLabel;
    Color resultColor = const Color(0xFF64FFDA);

    if (item.isCompression && outcome != null) {
      switch (outcome.status) {
        case CompressionOutcomeStatus.compressed:
          subtitle =
              '${item.originalExtension.toUpperCase()} · '
              '${_formatFileSize(originalSize ?? 0)} → '
              '${_formatFileSize(outputSize)}';

          resultLabel =
              '${outcome.reductionPercent.toStringAsFixed(1)}% smaller';
          break;

        case CompressionOutcomeStatus.noSavings:
          subtitle =
              '${item.originalExtension.toUpperCase()} · '
              '${_formatFileSize(outcome.originalSizeBytes)}';

          resultLabel = 'Original retained · No size reduction';
          resultColor = Colors.orangeAccent;
          break;

        case CompressionOutcomeStatus.failed:
          subtitle =
              '${item.originalExtension.toUpperCase()} · Compression failed';

          resultLabel = 'Not completed';
          resultColor = Colors.redAccent;
          break;
      }
    } else {
      subtitle = item.isCompression
          ? '${item.originalExtension.toUpperCase()} · '
                '${_formatFileSize(item.file.size)}'
          : '${item.originalExtension.toUpperCase()} → '
                '${item.selectedTargetExtension?.toUpperCase()} · '
                '${_formatFileSize(item.file.size)}';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              item.isCompression
                  ? Icons.compress_rounded
                  : Icons.insert_drive_file_outlined,
              color: Colors.white70,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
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
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                if (resultLabel != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    resultLabel,
                    style: TextStyle(
                      color: resultColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              final path = item.file.path;
              if (path == null) return;

              final result = await OpenFilex.open(path);

              if (result.type != ResultType.done && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Could not open file: ${result.message}'),
                  ),
                );
              }
            },
            child: const Text(
              'Open',
              style: TextStyle(
                color: Color(0xFF64FFDA),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFailedFileRow(FileOperationItem item) {
    final failure = item.failure;

    final formatDetails = item.isCompression
        ? "${item.originalExtension.toUpperCase()} · Compression"
        : "${item.originalExtension.toUpperCase()} → "
              "${item.selectedTargetExtension?.toUpperCase()}";

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(
            item.isCompression
                ? Icons.compress
                : Icons.insert_drive_file_outlined,
            color: Colors.grey[400],
            size: 24,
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
                const SizedBox(height: 3),
                Text(
                  formatDetails,
                  style: TextStyle(color: Colors.grey[500], fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  failure?.message ?? "Couldn't process this file",
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(Icons.close_rounded, color: Colors.redAccent, size: 24),
        ],
      ),
    );
  }

  Widget _buildResultHeading(String title, {bool isError = false}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          color: isError ? Colors.redAccent : Colors.grey,
          fontSize: 11,
          letterSpacing: 1.2,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildFailureGroupHeading(
    OperationFailureCategory category,
    int count,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              category.label,
              style: const TextStyle(
                color: Colors.redAccent,
                fontSize: 10,
                letterSpacing: 1,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            "$count",
            style: const TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildCompressionStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(color: Colors.white54, fontSize: 10),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final successfulOperations = operations
        .where((op) => op.status == ConversionStatus.done)
        .toList();

    final failedOperations = operations
        .where((op) => op.status == ConversionStatus.failed)
        .toList();

    final failedGroups = <OperationFailureCategory, List<FileOperationItem>>{};

    for (final operation in failedOperations) {
      final category =
          operation.failure?.category ?? OperationFailureCategory.processing;

      failedGroups.putIfAbsent(category, () => []).add(operation);
    }

    final resultRows = <Widget>[];

    if (successfulOperations.isNotEmpty) {
      resultRows.add(
        _buildResultHeading("COMPLETED (${successfulOperations.length})"),
      );

      for (final item in successfulOperations) {
        resultRows.add(_buildSuccessfulFileRow(context, item));
      }
    }

    if (failedOperations.isNotEmpty) {
      resultRows.add(
        _buildResultHeading(
          "NOT COMPLETED (${failedOperations.length})",
          isError: true,
        ),
      );

      for (final category in OperationFailureCategory.values) {
        final group = failedGroups[category];

        if (group == null || group.isEmpty) continue;

        resultRows.add(_buildFailureGroupHeading(category, group.length));

        for (final item in group) {
          resultRows.add(_buildFailedFileRow(item));
        }
      }
    }

    final successCount = successfulOperations.length;
    final failedCount = failedOperations.length;

    final compressionResults = successfulOperations
        .where(
          (operation) =>
              operation.isCompression && operation.compressionOutcome != null,
        )
        .map((operation) => operation.compressionOutcome!)
        .toList();

    final totalBytesSaved = compressionResults.fold<int>(
      0,
      (total, outcome) => total + outcome.bytesSaved,
    );

    final totalOriginalBytes = compressionResults.fold<int>(
      0,
      (total, outcome) => total + outcome.originalSizeBytes,
    );

    final totalReductionPercent = totalOriginalBytes > 0
        ? (totalBytesSaved / totalOriginalBytes) * 100
        : 0.0;

    final noSavingsCount = compressionResults
        .where(
          (outcome) => outcome.status == CompressionOutcomeStatus.noSavings,
        )
        .length;

    final hasCompressionResults = compressionResults.isNotEmpty;

    final resultColor = failedCount == 0
        ? const Color(0xFF64FFDA)
        : successCount == 0
        ? Colors.redAccent
        : Colors.orangeAccent;

    final resultIcon = failedCount == 0
        ? Icons.check
        : successCount == 0
        ? Icons.close_rounded
        : Icons.warning_amber_rounded;

    final summaryText = failedCount == 0
        ? '$successCount files processed successfully'
        : '$successCount successful · $failedCount failed';
    return Scaffold(
      backgroundColor: const Color(0xFF121315),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          // 🚀 FIX: Wrap layout in a single scroll view + explicit padding instead of broken Spacers to prevent thread freezing
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- TOP CLOSE BUTTON ---
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 24),
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),
                      // --- CONCENTRIC HERO SUCCESS BADGE ---
                      Center(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              height: 110,
                              width: 110,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: resultColor.withValues(alpha: 0.2),
                                  width: 2,
                                ),
                              ),
                            ),
                            Container(
                              height: 90,
                              width: 90,
                              decoration: BoxDecoration(
                                color: resultColor,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                resultIcon,
                                color: const Color(0xFF121315),
                                size: 44,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),

                      // --- HEADINGS ---
                      Center(
                        child: Text(
                          "Process Complete",
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          summaryText,
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 36),
                      if (hasCompressionResults) ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E2024),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'COMPRESSION SUMMARY',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 10,
                                  letterSpacing: 1.2,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _formatFileSize(totalBytesSaved),
                                          style: const TextStyle(
                                            color: Color(0xFF64FFDA),
                                            fontSize: 25,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        const Text(
                                          'Total space saved',
                                          style: TextStyle(
                                            color: Colors.white54,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${totalReductionPercent.toStringAsFixed(1)}%',
                                    style: const TextStyle(
                                      color: Color(0xFF64FFDA),
                                      fontSize: 21,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              const Divider(color: Colors.white12, height: 1),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildCompressionStat(
                                      'Compressed',
                                      '${compressionResults.length - noSavingsCount}',
                                    ),
                                  ),
                                  Expanded(
                                    child: _buildCompressionStat(
                                      'Original retained',
                                      '$noSavingsCount',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                      // --- DUAL MAIN ACTION BUTTONS ---
                      if (successfulOperations.isNotEmpty) ...[
                        ElevatedButton.icon(
                          onPressed: () => _downloadAllFiles(context),
                          icon: const Icon(
                            Icons.file_download_outlined,
                            color: Color(0xFF121315),
                          ),
                          label: Text(
                            successfulOperations.length == operations.length
                                ? "Save All to Device"
                                : "Save Successful Files",
                            style: const TextStyle(
                              color: Color(0xFF121315),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF64FFDA),
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            elevation: 0,
                          ),
                        ),
                        const SizedBox(height: 12),

                        OutlinedButton.icon(
                          onPressed: _shareAllFiles,
                          icon: const Icon(
                            Icons.share_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          label: Text(
                            successfulOperations.length == operations.length
                                ? "Share All"
                                : "Share Successful Files",
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                              fontSize: 16,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            side: const BorderSide(
                              color: Colors.white30,
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                        const SizedBox(height: 36),
                      ],
                      // --- PROCESSED FILES CONSTRAINED QUEUE BOX ---
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E2024),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: Colors.white10),
                                ),
                              ),
                              child: const Text(
                                "RESULTS",
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 11,
                                  letterSpacing: 1.2,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),

                            // Core List Scroll Area
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight:
                                    MediaQuery.of(context).size.height * 0.3,
                              ),
                              child: ListView.separated(
                                shrinkWrap: true,
                                physics: const ClampingScrollPhysics(),
                                itemCount: resultRows.length,
                                separatorBuilder: (_, _) => const Divider(
                                  color: Colors.white10,
                                  height: 1,
                                ),
                                itemBuilder: (context, index) {
                                  return resultRows[index];
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),

              // --- BOTTOM BACK LINK ---
              Center(
                child: TextButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text(
                    "Return to Dashboard",
                    style: TextStyle(
                      color: Colors.grey,
                      decoration: TextDecoration.underline,
                    ),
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
