import 'package:flutter/material.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:file_picker/file_picker.dart';
import 'package:velocity/models/file_operation_model.dart';
import 'package:velocity/screens/configScreens/conversion_config_page.dart';
import 'package:velocity/screens/mainScreens/home_page.dart';
import 'package:velocity/data/conversion_format_registry.dart';

class FilePickerPage extends StatefulWidget {
  final String title;
  final String subtitle;
  final Widget Function(List<FileOperationItem> operations)? onFilesPicked;
  final bool allowAnyFile;
  final bool allowMultiple;
  final List<String>? allowedExtensions;
  final Map<String, List<String>>? supportedFormatGroups;

  const FilePickerPage({
    super.key,
    this.title = 'CONVERTER',
    this.subtitle = 'Convert documents, images, and audio seamlessly.',
    this.onFilesPicked,
    this.allowAnyFile = false,
    this.allowMultiple = true,
    this.allowedExtensions,
    this.supportedFormatGroups,
  });

  @override
  State<FilePickerPage> createState() => _FilePickerPageState();
}

class _FilePickerPageState extends State<FilePickerPage> {
  // 1. ADD STATE VARIABLE
  bool _isLoading = false;

  void _setLoading(bool value) {
    if (mounted) {
      setState(() {
        _isLoading = value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title.toUpperCase()),
        centerTitle: true,
        leading: BackButton(
          color: Colors.grey,
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
      ),
      // 2. WRAP BODY IN A STACK TO ALLOW OVERLAYS
      body: Stack(
        children: [
          Center(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    widget.subtitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                _buildSupportedFormats(),
                Expanded(
                  child: RepaintBoundary(
                    child: GestureDetector(
                      onTap: () async {
                        // Prevent multiple taps while loading
                        if (_isLoading) return;

                        // Start loading spinner
                        _setLoading(true);

                        try {
                          List<PlatformFile>? pickedFiles;

                          final filterType =
                              widget.allowedExtensions != null &&
                                  widget.allowedExtensions!.isNotEmpty
                              ? FileType.custom
                              : FileType.any;

                          if (widget.allowMultiple) {
                            final result = await FilePicker.pickFiles(
                              type: filterType,
                              allowedExtensions: widget.allowedExtensions,
                            );
                            pickedFiles = result?.files;
                          } else {
                            final singleFile = await FilePicker.pickFile(
                              type: filterType,
                              allowedExtensions: widget.allowedExtensions,
                            );
                            pickedFiles = singleFile != null
                                ? [singleFile]
                                : null;
                          }

                          if (pickedFiles != null && pickedFiles.isNotEmpty) {
                            final operations = <FileOperationItem>[];
                            for (final file in pickedFiles) {
                              final extension = (file.extension ?? "")
                                  .toLowerCase();

                              if (!widget.allowAnyFile) {
                                final supportedTargets =
                                    FormatRegistry.getAvailableTargets(
                                      extension,
                                    );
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
                              // Turn off loading right before pushing so it doesn't linger
                              // if the user pops back to this screen later.
                              _setLoading(false);

                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      widget.onFilesPicked?.call(operations) ??
                                      FileDetailsPage(operations: operations),
                                ),
                              );
                              return; // Exit early so we don't hit the finally block yet
                            }
                          } else {
                            print("User canceled the picker");
                          }
                        } finally {
                          // Stop loading spinner if they cancel or an error occurs
                          _setLoading(false);
                        }
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        padding: const EdgeInsets.all(16.0),
                        child: DottedBorder(
                          color: Theme.of(context).colorScheme.outline,
                          strokeWidth: 1.5,
                          dashPattern: const [6, 4],
                          borderType: BorderType.RRect,
                          radius: const Radius.circular(16),
                          child: Container(
                            width: double.infinity,
                            height: double.infinity,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF005A53),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.file_upload,
                                      size: 28,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  Text(
                                    'Tap to browse',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'or drag and drop files here',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 24),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.15,
                                      ),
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

          // 3. THE LOADING OVERLAY
          if (_isLoading)
            Container(
              color: Colors.black.withValues(
                alpha: .4,
              ), // Darkens the background slightly
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
      bottomNavigationBar: bottomNavBar(context, 0),
    );
  }

  Widget _buildSupportedFormats() {
    if (widget.supportedFormatGroups == null) {
      return const SizedBox.shrink();
    }

    return TextButton.icon(
      onPressed: () => _showSupportedFormats(),
      icon: const Icon(Icons.info_outline, size: 16),
      label: const Text('Supported formats'),
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
    );
  }

  void _showSupportedFormats() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Supported formats',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 20),

                ...widget.supportedFormatGroups!.entries.map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          entry.value.map((e) => e.toUpperCase()).join(' · '),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}
