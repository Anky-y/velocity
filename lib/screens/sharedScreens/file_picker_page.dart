import 'package:flutter/material.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:file_picker/file_picker.dart';
import 'package:velocity/models/file_operation_model.dart';
import 'package:velocity/screens/configScreens/conversion_config_page.dart';
import 'package:velocity/screens/mainScreens/home_page.dart';
import 'package:velocity/data/format_registry.dart';

class FilePickerPage extends StatefulWidget {
  final String title;
  final String subtitle;
  final Widget Function(List<FileOperationItem> operations)? onFilesPicked;
  final bool allowAnyFile;
  final bool allowMultiple;
  final List<String>? allowedExtensions;

  /// Formats accepted by this service. Used for the on-screen hint and
  /// post-selection validation without changing Android's native picker mode.
  final List<String>? supportedExtensions;

  const FilePickerPage({
    super.key,
    this.title = 'CONVERTER',
    this.subtitle = 'Convert documents, images, and audio seamlessly.',
    this.onFilesPicked,
    this.allowAnyFile = false,
    this.allowMultiple = true,
    this.allowedExtensions,
    this.supportedExtensions,
  });

  @override
  State<FilePickerPage> createState() => _FilePickerPageState();
}

class _FilePickerPageState extends State<FilePickerPage> {
  bool _isLoading = false;

  List<String> get _displaySupportedExtensions {
    final source = widget.supportedExtensions ?? widget.allowedExtensions ?? [];
    return source
        .map(FormatRegistry.normalizeExtension)
        .where((extension) => extension.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  Widget _buildSupportedFormatsPanel(BuildContext context) {
    final extensions = _displaySupportedExtensions;
    if (extensions.isEmpty) return const SizedBox.shrink();

    final grouped = <String, List<String>>{};
    for (final extension in extensions) {
      final category = extension == 'pdf'
          ? 'PDF'
          : FormatRegistry.extensionToCategory[extension] ?? 'Other';
      grouped.putIfAbsent(category, () => []).add(extension.toUpperCase());
    }

    final summary = grouped.keys.join(' · ');
    final colors = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: Icon(
            Icons.info_outline_rounded,
            size: 19,
            color: colors.primary,
          ),
          title: const Text(
            'Supported formats',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${extensions.length} formats · $summary',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          children: [
            for (final entry in grouped.entries) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 6),
                  child: Text(
                    entry.key,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: entry.value.map((extension) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        extension,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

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
                if (_displaySupportedExtensions.isNotEmpty)
                  _buildSupportedFormatsPanel(context),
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
                            final unsupportedFiles = <String>[];
                            final supportedSet = _displaySupportedExtensions.toSet();

                            for (final file in pickedFiles) {
                              final extension = FormatRegistry.normalizeExtension(
                                file.extension ?? '',
                              );

                              final bool isSupported = supportedSet.isNotEmpty
                                  ? supportedSet.contains(extension)
                                  : widget.allowAnyFile ||
                                      FormatRegistry.getAvailableTargets(extension).isNotEmpty;

                              if (!isSupported) {
                                unsupportedFiles.add(file.name);
                                continue;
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

                            if (unsupportedFiles.isNotEmpty && context.mounted) {
                              final names = unsupportedFiles.take(2).join(', ');
                              final more = unsupportedFiles.length > 2
                                  ? ' and ${unsupportedFiles.length - 2} more'
                                  : '';
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Skipped ${unsupportedFiles.length} unsupported file(s): $names$more.',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }

                            if (operations.isEmpty) {
                              if (context.mounted) {
                                final supported = _displaySupportedExtensions
                                    .map((extension) => extension.toUpperCase())
                                    .join(', ');
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      supported.isEmpty
                                          ? 'No supported files were selected.'
                                          : 'No supported files selected. Supported: $supported',
                                    ),
                                    behavior: SnackBarBehavior.floating,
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
}
