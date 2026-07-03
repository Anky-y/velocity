import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:velocity/core/helper/util.dart';
import 'package:velocity/data/format_registry.dart';
import 'package:velocity/models/fileOperationModel.dart';
import 'package:velocity/screens/progressPage.dart';
import 'package:velocity/screens/completedPage.dart';

class CompressorConfigPage extends StatefulWidget {
  final List<FileOperationItem> operations;

  const CompressorConfigPage({super.key, required this.operations});

  @override
  State<CompressorConfigPage> createState() => _CompressorConfigPageState();
}

class _CompressorConfigPageState extends State<CompressorConfigPage> {
  // --- SHARED SETTINGS ---
  String compressionProfile = 'Balanced';

  // --- IMAGE SETTINGS ---
  double imageQuality = 75;
  String imageResize = 'Original';
  bool imagePreserveMetadata = true;

  // --- VIDEO SETTINGS ---
  String videoResolution = 'Original';
  double videoQuality = 23; // Common default for CRF
  String videoFrameRate = 'Keep Original';
  String videoAudioQuality = 'Keep';

  // --- AUDIO SETTINGS ---
  String audioBitrate = '192 kbps';
  String audioSampleRate = 'Keep';
  String audioChannels = 'Stereo';

  // --- PDF SETTINGS ---
  double pdfImageQuality = 60;
  String pdfDownscaleDpi = 'Off';
  bool pdfRemoveMetadata = true;

  Future<void> _startCompression() async {
    if (widget.operations.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ConversionProgressPage(
          operations: widget.operations,
          title: 'Compressing',
          cancelButtonLabel: 'Cancel Compression',
          executeOperation: _executeCompression,
          completedPageBuilder: (completedOps) =>
              ConversionCompletedPage(operations: completedOps),
        ),
      ),
    );
  }

  Future<File> _executeCompression(
    FileOperationItem operation,
    void Function(double progress) onProgress,
  ) async {
    final inputPath = operation.file.path;
    if (inputPath == null) {
      throw Exception('Source file path is missing.');
    }

    final sourceFile = File(inputPath);
    if (!await sourceFile.exists()) {
      throw Exception('Source file not found on disk.');
    }

    final tempDir = await getTemporaryDirectory();
    final originalName = p.basenameWithoutExtension(inputPath);
    final outputPath = p.join(
      tempDir.path,
      '${originalName}_compressed.${operation.originalExtension}',
    );

    final mediaType = FormatRegistry.getMediaType(operation.originalExtension);
    debugPrint(
      'Starting compression profile ($compressionProfile) for type: $mediaType',
    );

    onProgress(0.1);
    final outputFile = await sourceFile.copy(outputPath);
    await Future.delayed(const Duration(milliseconds: 400));
    onProgress(1.0);
    return outputFile;
  }

  // Automatically aligns internal adjustments when macro global profile shifts
  void _applyProfilePresets(String profile) {
    switch (profile) {
      case 'Maximum Quality':
        imageQuality = 92;
        videoQuality = 18; // High quality CRF
        pdfImageQuality = 85;
        audioBitrate = '320 kbps';
        audioSampleRate = 'Keep';
        audioChannels = 'Stereo';
        break;
      case 'Balanced':
        imageQuality = 75;
        videoQuality = 23; // Balanced CRF
        pdfImageQuality = 60;
        audioBitrate = '192 kbps';
        audioSampleRate = 'Keep';
        audioChannels = 'Stereo';
        break;
      case 'Maximum Compression':
        imageQuality = 50;
        videoQuality = 28; // Highly compressed CRF
        pdfImageQuality = 40;
        audioBitrate = '96 kbps';
        audioSampleRate = 'Keep';
        audioChannels =
            'Mono'; // Drops down to Mono to maximize storage savings
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Collect uniquely identified media types in the operation list queue
    final presentMediaTypes = widget.operations
        .map((op) => FormatRegistry.getMediaType(op.originalExtension))
        .toSet();

    return Scaffold(
      appBar: AppBar(
        title: Text("Compressor".toUpperCase()),
        centerTitle: true,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Use CustomScrollView to completely isolate layouts from overflows
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    // --- GLOBAL COMPRESSION PROFILE CARD ---
                    SliverToBoxAdapter(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 12.0,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Wrapped in Expanded to stop right text overflow entirely
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    "COMPRESSION PROFILE",
                                    style: Theme.of(context).textTheme.bodyLarge
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "Preset for ${widget.operations.length} queued files",
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            DropdownButton<String>(
                              value: compressionProfile,
                              underline: const SizedBox(),
                              icon: const Icon(Icons.tune_rounded),
                              items: const [
                                DropdownMenuItem(
                                  value: 'Maximum Quality',
                                  child: Text('Max Quality'),
                                ),
                                DropdownMenuItem(
                                  value: 'Balanced',
                                  child: Text('Balanced'),
                                ),
                                DropdownMenuItem(
                                  value: 'Maximum Compression',
                                  child: Text('Max Compress'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() {
                                    compressionProfile = val;
                                    _applyProfilePresets(val);
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 16)),

                    // --- DYNAMIC FINE-TUNING ACCORDIONS (Handles Mixed Media Safely) ---
                    if (presentMediaTypes.isNotEmpty) ...[
                      SliverToBoxAdapter(
                        child: Text(
                          "Fine-tune Formats",
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 6)),
                      SliverList(
                        delegate: SliverChildListDelegate(
                          _buildDynamicAccordions(presentMediaTypes),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                    ],

                    // --- QUEUE HEADER ---
                    SliverToBoxAdapter(
                      child: Text(
                        "Queue (${widget.operations.length})",
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 8)),

                    // --- QUEUE LIST ---
                    SliverList(
                      delegate: SliverChildBuilderDelegate((
                        BuildContext context,
                        int index,
                      ) {
                        final operation = widget.operations[index];
                        final mediaType = FormatRegistry.getMediaType(
                          operation.originalExtension,
                        );

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10.0),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(5),
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceContainer,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Row(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12.0),
                                    child: Container(
                                      height: 40,
                                      width: 40,
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerHigh
                                            .withValues(alpha: 0.6),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: _getFileIcon(mediaType),
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          operation.file.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodyLarge,
                                        ),
                                        Text(
                                          "${operation.file.size.toReadableSize} · ${operation.originalExtension.toUpperCase()}",
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close, size: 20),
                                    color: Colors.grey,
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      setState(() {
                                        widget.operations.removeAt(index);
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }, childCount: widget.operations.length),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // --- EXECUTE COMPRESSION BUTTON ---
              ElevatedButton.icon(
                onPressed: widget.operations.isNotEmpty
                    ? _startCompression
                    : null,
                icon: const Icon(Icons.compress, color: Colors.black),
                label: Text(
                  "COMPRESS ${widget.operations.length} FILES",
                  style: const TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== CONFIGURATION SECTIONS BUILDERS ====================

  List<Widget> _buildDynamicAccordions(Set<String> types) {
    return [
      if (types.contains('image'))
        _customExpansionTile(
          title: "🖼  Image Settings",
          children: _buildImageConfig(),
        ),
      if (types.contains('video'))
        _customExpansionTile(
          title: "🎥  Video Settings",
          children: _buildVideoConfig(),
        ),
      if (types.contains('audio'))
        _customExpansionTile(
          title: "🎵  Audio Settings",
          children: _buildAudioConfig(),
        ),
      if (types.contains('document') ||
          types.any((t) => t == 'pdf' || t == 'default'))
        _customExpansionTile(
          title: "📄  PDF & Document Settings",
          children: _buildPdfConfig(),
        ),
    ];
  }

  Widget _customExpansionTile({
    required String title,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: ExpansionTile(
        title: Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        visualDensity: VisualDensity.compact,
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: children,
      ),
    );
  }

  List<Widget> _buildImageConfig() {
    return [
      _sliderRow('Quality', imageQuality, 1, 100, '${imageQuality.toInt()}%', (
        val,
      ) {
        setState(() => imageQuality = val);
      }),
      _dropdownRow(
        'Resize Strategy',
        imageResize,
        ['Original', '75%', '50%', 'Custom'],
        (val) {
          if (val != null) setState(() => imageResize = val);
        },
      ),
      _toggleRow('Preserve Image Metadata', imagePreserveMetadata, (val) {
        setState(() => imagePreserveMetadata = val);
      }),
    ];
  }

  List<Widget> _buildVideoConfig() {
    return [
      _dropdownRow(
        'Resolution Target',
        videoResolution,
        ['Original', '1080p', '720p', '480p'],
        (val) {
          if (val != null) setState(() => videoResolution = val);
        },
      ),
      _sliderRow(
        'Video CRF / Quality',
        videoQuality,
        1,
        51,
        'CRF ${videoQuality.toInt()}',
        (val) {
          setState(() => videoQuality = val);
        },
      ),
      _dropdownRow(
        'Frame Rate Control',
        videoFrameRate,
        ['Keep Original', '30 FPS', '60 FPS'],
        (val) {
          if (val != null) setState(() => videoFrameRate = val);
        },
      ),
      _dropdownRow(
        'Audio Bitrate',
        videoAudioQuality,
        ['Keep', '320 kbps', '192 kbps', '128 kbps'],
        (val) {
          if (val != null) setState(() => videoAudioQuality = val);
        },
      ),
    ];
  }

  List<Widget> _buildAudioConfig() {
    return [
      _dropdownRow(
        'Target Bitrate',
        audioBitrate,
        ['320 kbps', '256 kbps', '192 kbps', '128 kbps', '96 kbps'],
        (val) {
          if (val != null) setState(() => audioBitrate = val);
        },
      ),
      _dropdownRow(
        'Sample Rate',
        audioSampleRate,
        ['Keep', '48kHz', '44.1kHz'],
        (val) {
          if (val != null) setState(() => audioSampleRate = val);
        },
      ),
      _dropdownRow('Audio Channels', audioChannels, ['Stereo', 'Mono'], (val) {
        if (val != null) setState(() => audioChannels = val);
      }),
    ];
  }

  List<Widget> _buildPdfConfig() {
    return [
      _sliderRow(
        'Raster Image Quality',
        pdfImageQuality,
        1,
        100,
        '${pdfImageQuality.toInt()}%',
        (val) {
          setState(() => pdfImageQuality = val);
        },
      ),
      _dropdownRow(
        'Downscale Resolution',
        pdfDownscaleDpi,
        ['Off', '300 DPI', '150 DPI', '72 DPI'],
        (val) {
          if (val != null) setState(() => pdfDownscaleDpi = val);
        },
      ),
      _toggleRow('Strip Document Metadata', pdfRemoveMetadata, (val) {
        setState(() => pdfRemoveMetadata = val);
      }),
    ];
  }

  // ==================== REUSABLE INNER UI PATTERNS ====================

  Widget _sliderRow(
    String label,
    double val,
    double min,
    double max,
    String displayLabel,
    ValueChanged<double> change,
  ) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
        Expanded(
          flex: 5,
          child: Slider(
            value: val,
            min: min,
            max: max,
            divisions: (max - min).toInt() == 0 ? 1 : (max - min).toInt(),
            onChanged: change,
          ),
        ),
        SizedBox(
          width: 45,
          child: Text(
            displayLabel,
            style: const TextStyle(fontSize: 12),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }

  Widget _dropdownRow(
    String label,
    String value,
    List<String> items,
    ValueChanged<String?> change,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          DropdownButton<String>(
            value: value,
            isDense: true,
            underline: const SizedBox(),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 13,
            ),
            items: items
                .map((i) => DropdownMenuItem(value: i, child: Text(i)))
                .toList(),
            onChanged: change,
          ),
        ],
      ),
    );
  }

  Widget _toggleRow(String label, bool value, ValueChanged<bool> change) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        Switch.adaptive(value: value, onChanged: change),
      ],
    );
  }
}

Widget _getFileIcon(String mediaType) {
  switch (mediaType) {
    case 'image':
      return const Icon(Icons.image_outlined, color: Colors.teal, size: 24);
    case 'audio':
      return const Icon(
        Icons.audiotrack_rounded,
        color: Colors.orangeAccent,
        size: 24,
      );
    case 'video':
      return const Icon(
        Icons.video_collection_outlined,
        color: Colors.blueAccent,
        size: 24,
      );
    case 'document':
    default:
      return const Icon(
        Icons.description_outlined,
        color: Colors.grey,
        size: 24,
      );
  }
}
