import 'package:flutter/material.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:file_picker/file_picker.dart';
import 'package:velocity/models/fileOperationModel.dart';
import 'package:velocity/screens/conversionConfigPage.dart';
import 'package:velocity/screens/homePage.dart';
import 'package:velocity/data/format_registry.dart';

class FilePickerPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget Function(List<FileOperationItem> operations)? onFilesPicked;
  final bool allowAnyFile;
  final bool allowMultiple; // <-- NEW
  final List<String>? allowedExtensions; // <-- NEW

  const FilePickerPage({
    super.key,
    this.title = 'CONVERTER',
    this.subtitle = 'Convert documents, images, and audio seamlessly.',
    this.onFilesPicked,
    this.allowAnyFile = false,
    this.allowMultiple = true,
    this.allowedExtensions,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title.toUpperCase()),
        centerTitle: true,
        leading: BackButton(
          color: Colors.grey,
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
      ),
      body: Center(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            // Use Expanded so the widget dynamically fills the remaining vertical/horizontal space
            Expanded(
              child: RepaintBoundary(
                child: GestureDetector(
                  onTap: () async {
                    List<PlatformFile>? pickedFiles;

                    // 1. Determine the file type filter
                    final filterType =
                        allowedExtensions != null &&
                            allowedExtensions!.isNotEmpty
                        ? FileType.custom
                        : FileType.any;

                    // 2. Branch based on allowMultiple to completely avoid the deprecation warning
                    if (allowMultiple) {
                      // Multiple files: Returns a FilePickerResult
                      final result = await FilePicker.pickFiles(
                        type: filterType,
                        allowedExtensions: allowedExtensions,
                      );
                      pickedFiles = result?.files;
                    } else {
                      // Single file: Returns a PlatformFile directly
                      final singleFile = await FilePicker.pickFile(
                        type: filterType,
                        allowedExtensions: allowedExtensions,
                      );
                      // Wrap it in a list so the rest of your loop works identical to before
                      pickedFiles = singleFile != null ? [singleFile] : null;
                    }

                    // 3. Process the files
                    if (pickedFiles != null && pickedFiles.isNotEmpty) {
                      final operations = <FileOperationItem>[];
                      for (final file in pickedFiles) {
                        final extension = (file.extension ?? "").toLowerCase();

                        if (!allowAnyFile) {
                          final supportedTargets =
                              FormatRegistry.getAvailableTargets(extension);
                          if (supportedTargets.isEmpty) {
                            continue;
                          }
                        }

                        operations.add(
                          FileOperationItem(
                            id: file.identifier ?? file.name,
                            file: file,
                            originalSize: file.size,
                            originalExtension: extension,
                          ),
                        );
                      }

                      if (operations.isEmpty) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No supported files were selected.',
                              ),
                            ),
                          );
                        }
                        return;
                      }

                      if (context.mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                onFilesPicked?.call(operations) ??
                                FileDetailsPage(operations: operations),
                          ),
                        );
                      }
                    } else {
                      print("User canceled the picker");
                    }
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      // Darker background matching your UI screenshot
                      borderRadius: BorderRadius.circular(16),
                    ),
                    // Padding inside the outer card container
                    padding: const EdgeInsets.all(16.0),
                    child: DottedBorder(
                      color: Theme.of(context).colorScheme.outline,
                      strokeWidth: 1.5,
                      dashPattern: const [6, 4],
                      borderType: BorderType.RRect,
                      radius: const Radius.circular(16),
                      child: Container(
                        // Forces the inner container to expand and match its parent boundaries completely
                        width: double.infinity,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          // color: Theme.of(context).colorScheme.secondary,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 1. Sleek circular badge wrapper for the icon
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: const BoxDecoration(
                                  color: Color(
                                    0xFF005A53,
                                  ), // Teal circle background
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.file_upload,
                                  size: 28,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 20),

                              // 2. Bold title text
                              Text(
                                'Tap to browse',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 6),
                              // 3. Subtitle description
                              Text(
                                'or drag and drop files here',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 24),

                              // 4. "Multiple files supported" Chip pill
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.layers_outlined,
                                      size: 14,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Multiple files supported',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: bottomNavBar(context, 0),
    );
  }
}
