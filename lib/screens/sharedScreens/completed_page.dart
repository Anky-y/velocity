import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:velocity/data/format_registry.dart';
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

      for (final item in operations) {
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
        .where((op) => op.file.path != null)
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

  @override
  Widget build(BuildContext context) {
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
                                  color: const Color(
                                    0xFF64FFDA,
                                  ).withValues(alpha: 0.2),
                                  width: 2,
                                ),
                              ),
                            ),
                            Container(
                              height: 90,
                              width: 90,
                              decoration: const BoxDecoration(
                                color: Color(0xFF64FFDA),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check,
                                color: Color(0xFF121315),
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
                          "${operations.length} files processed successfully",
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 36),

                      // --- DUAL MAIN ACTION BUTTONS ---
                      ElevatedButton.icon(
                        onPressed: () => _downloadAllFiles(context),
                        icon: const Icon(
                          Icons.file_download_outlined,
                          color: Color(0xFF121315),
                        ),
                        label: const Text(
                          "Save All to Device",
                          style: TextStyle(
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
                        label: const Text(
                          "Share All",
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
                                "PROCESSED FILES",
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
                                itemCount: operations.length,
                                separatorBuilder: (_, _) => const Divider(
                                  color: Colors.white10,
                                  height: 1,
                                ),
                                itemBuilder: (context, index) {
                                  final item = operations[index];
                                  final newSizeInMB =
                                      (item.file.size / (1024 * 1024))
                                          .toStringAsFixed(1);

                                  final String sizeDisplay;
                                  if (item.originalSize != null) {
                                    final oldSizeInMB =
                                        (item.originalSize! / (1024 * 1024))
                                            .toStringAsFixed(1);
                                    sizeDisplay =
                                        "$oldSizeInMB MB → $newSizeInMB MB";
                                  } else {
                                    sizeDisplay = "$newSizeInMB MB";
                                  }

                                  // Combine format labels with the size progression
                                  final String subtitleDetails =
                                      item.isCompression
                                      ? "${item.originalExtension.toUpperCase()} · $sizeDisplay"
                                      : "${item.originalExtension.toUpperCase()} → ${item.selectedTargetExtension?.toUpperCase()} · $sizeDisplay";

                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16.0,
                                      vertical: 12.0,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.05,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Icon(
                                            item.isCompression
                                                ? Icons.compress
                                                : Icons.movie_creation_outlined,
                                            color: Colors.grey[400],
                                            size: 22,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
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
                                                subtitleDetails,
                                                style: TextStyle(
                                                  color: Colors.grey[500],
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () async {
                                            if (item.file.path != null) {
                                              final result =
                                                  await OpenFilex.open(
                                                    item.file.path!,
                                                  );
                                              if (result.type !=
                                                      ResultType.done &&
                                                  context.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      "Could not open file: ${result.message}",
                                                    ),
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          child: const Text(
                                            "Open",
                                            style: TextStyle(
                                              color: Color(0xFF64FFDA),
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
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
