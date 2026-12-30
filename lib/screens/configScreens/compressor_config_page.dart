import 'dart:io';
import 'package:flutter/material.dart';
import 'package:velocity/core/helper/util.dart';
import 'package:velocity/data/compression_format_registry.dart';
import 'package:velocity/data/conversion_format_registry.dart';
import 'package:velocity/models/compression_outcome.dart';
import 'package:velocity/models/file_operation_model.dart';
import 'package:velocity/models/operation_cancellation.dart';
import 'package:velocity/models/operation_failure.dart';
import 'package:velocity/screens/sharedScreens/progress_page.dart';
import 'package:velocity/screens/sharedScreens/completed_page.dart';
import 'package:velocity/services/compression/compression_manager.dart';

class CompressorConfigPage extends StatefulWidget {
  final List<FileOperationItem> operations;

  const CompressorConfigPage({super.key, required this.operations});

  @override
  State<CompressorConfigPage> createState() => _CompressorConfigPageState();
}

class _CompressorConfigPageState extends State<CompressorConfigPage> {
  // --- LOCAL MUTABLE QUEUES ---
  late List<FileOperationItem> _activeOperations;
  List<FileOperationItem> _skippedOperations = [];
  // --- SHARED SETTINGS ---
  String compressionProfile = 'Balanced';

  // --- IMAGE SETTINGS ---
  double imageQuality = 75;
  String imageResize = 'Original';
  bool imagePreserveMetadata = true;

  // --- VIDEO SETTINGS ---
  String videoResolution = 'Original';
  double videoQuality = 23; // Common default for CRF

  // --- AUDIO SETTINGS ---
  String audioBitrate = '192 kbps';
  String audioSampleRate = 'Keep';
  String audioChannels = 'Keep';

  String audioFlacCompressionLevel = '5';
  String audioWavEncoding = 'PCM';

  @override
  void initState() {
    super.initState();
    _initializeAndFilterQueue();
  }

  void _initializeAndFilterQueue() {
    _activeOperations = [];
    _skippedOperations = [];

    for (final op in widget.operations) {
      if (CompressionFormatRegistry.isSupported(op.originalExtension)) {
        _activeOperations.add(op);
      } else {
        _skippedOperations.add(op);
      }
    }
  }

  Future<void> _startCompression() async {
    if (_activeOperations.isEmpty) return;

    for (var operation in _activeOperations) {
      operation.isCompression = true;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ConversionProgressPage(
          operations: _activeOperations,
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
    OperationCancellationToken cancellationToken,
  ) async {
    final inputPath = operation.file.path;

    if (inputPath == null) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.source,
          code: 'source_path_missing',
          message: "Couldn't access the selected file.",
        ),
      );
    }

    // Clear any previous result before starting.
    operation.compressionOutcome = null;

    final outcome = await CompressionManager.execute(
      filePath: inputPath,
      extension: operation.originalExtension,
      onProgress: onProgress,
      cancellationToken: cancellationToken,

      // Image settings
      imageQuality: imageQuality,
      imageResize: imageResize,
      imagePreserveMetadata: imagePreserveMetadata,

      // Video settings
      videoQuality: videoQuality,
      videoResolution: videoResolution,

      // Audio settings
      audioBitrate: audioBitrate,
      audioSampleRate: audioSampleRate,
      audioChannels: audioChannels,
      audioFlacCompressionLevel: audioFlacCompressionLevel,
      audioWavEncoding: audioWavEncoding,
    );

    // Store the full outcome on the queued operation.
    operation.compressionOutcome = outcome;

    // Convert a failed outcome into the exception format
    // already understood by ConversionProgressPage.
    if (outcome.status == CompressionOutcomeStatus.failed) {
      throw OperationFailureException(outcome.failure!);
    }

    final outputFile = outcome.outputFile;

    if (outputFile == null) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.output,
          code: 'missing_compression_result',
          message: 'No usable compression result was returned.',
        ),
      );
    }

    // For noSavings, this is the original file.
    // For compressed, this is the smaller output file.
    return outputFile;
  }

  Widget _audioInfo(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context).colorScheme.secondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _videoInfo(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context).colorScheme.secondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pdfInfo(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context).colorScheme.secondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // Automatically aligns internal adjustments when macro global profile shifts
  void _applyProfilePresets(String profile) {
    switch (profile) {
      case 'Maximum Quality':
        imageQuality = 92;
        imageResize = 'Original';

        videoResolution = 'Original';
        videoQuality = 18;

        audioBitrate = '320 kbps';
        audioSampleRate = 'Keep';
        audioChannels = 'Keep';
        audioFlacCompressionLevel = '5';
        audioWavEncoding = 'PCM';
        break;

      case 'Balanced':
        imageQuality = 75;
        imageResize = 'Original';

        videoResolution = 'Original';
        videoQuality = 23;

        audioBitrate = '192 kbps';
        audioSampleRate = 'Keep';
        audioChannels = 'Keep';
        audioFlacCompressionLevel = '5';
        audioWavEncoding = 'PCM';
        break;

      case 'Maximum Compression':
        imageQuality = 50;
        imageResize = '75%';

        videoResolution = '720p';
        videoQuality = 28;

        audioBitrate = '96 kbps';
        audioSampleRate = 'Keep';
        audioChannels = 'Keep';
        audioFlacCompressionLevel = '12';
        audioWavEncoding = 'ADPCM';
        break;
    }
  }

  String get _profileDescription {
    switch (compressionProfile) {
      case 'Maximum Quality':
        return 'Prioritizes quality and original dimensions. Lossy formats '
            'are still re-encoded, so some quality loss is possible.';

      case 'Balanced':
        return 'A practical balance between output quality and file size. '
            'Original dimensions and audio channels are retained.';

      case 'Maximum Compression':
        return 'Uses more aggressive quality and size settings. Image and '
            'video dimensions may be reduced, and WAV uses lossy ADPCM.';

      default:
        return 'Custom settings. Each format uses only the controls that '
            'apply to it.';
    }
  }

  void _markCustom() {
    if (compressionProfile != 'Custom') {
      compressionProfile = 'Custom';
    }
  }

  @override
  Widget build(BuildContext context) {
    // Collect uniquely identified media types in the operation list queue
    final presentMediaTypes = _activeOperations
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
                    if (_skippedOperations.isNotEmpty) ...[
                      SliverToBoxAdapter(child: _buildSkippedFilesNotice()),
                      const SliverToBoxAdapter(child: SizedBox(height: 12)),
                    ],
                    SliverToBoxAdapter(
                      child: Card(
                        margin: EdgeInsets.zero,
                        color: Theme.of(context).colorScheme.surfaceContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'COMPRESSION PRESET',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${_activeOperations.length} files in this batch',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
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
                                      DropdownMenuItem(
                                        value: 'Custom',
                                        enabled: false,
                                        child: Text('Custom'),
                                      ),
                                    ],
                                    onChanged: (value) {
                                      if (value == null || value == 'Custom') {
                                        return;
                                      }

                                      setState(() {
                                        compressionProfile = value;
                                        _applyProfilePresets(value);
                                      });
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _profileDescription,
                                style: Theme.of(
                                  context,
                                ).textTheme.bodySmall?.copyWith(height: 1.4),
                              ),
                              const SizedBox(height: 6),

                              Text(
                                'Settings only affect compatible formats in your batch. '
                                'Original files are never modified.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.secondary,
                                    ),
                              ),
                            ],
                          ),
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
                        "Queue (${_activeOperations.length})",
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
                        final operation = _activeOperations[index];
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
                                        _activeOperations.removeAt(index);
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }, childCount: _activeOperations.length),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // --- EXECUTE COMPRESSION BUTTON ---
              ElevatedButton.icon(
                onPressed: _activeOperations.isNotEmpty
                    ? _startCompression
                    : null,
                icon: const Icon(Icons.compress, color: Colors.black),
                label: Text(
                  "COMPRESS ${_activeOperations.length} FILES",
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

  Set<String> _extensionsForCategory(String category) {
    return _activeOperations
        .map(
          (operation) => operation.originalExtension
              .toLowerCase()
              .replaceFirst('.', '')
              .trim(),
        )
        .where(
          (extension) =>
              CompressionFormatRegistry.getCategory(extension) == category,
        )
        .toSet();
  }

  bool _categorySupportsControl(String category, CompressionControl control) {
    final extensions = _extensionsForCategory(category);

    return extensions.any((extension) {
      final capabilities = CompressionFormatRegistry.getCapabilities(extension);

      return capabilities?.supportsControl(control) ?? false;
    });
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

  Widget _buildSkippedFilesNotice() {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerLow,
      child: ExpansionTile(
        leading: Icon(Icons.info_outline, color: colorScheme.tertiary),
        title: Text(
          '${_skippedOperations.length} unsupported '
          'file${_skippedOperations.length == 1 ? '' : 's'} skipped',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: const Text(
          'These files will not be compressed. Your originals are untouched.',
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.only(bottom: 8),
        children: _skippedOperations.map((operation) {
          final extension = operation.originalExtension.trim();

          return ListTile(
            dense: true,
            leading: const Icon(Icons.insert_drive_file_outlined, size: 20),
            title: Text(
              operation.file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(
              extension.isEmpty
                  ? 'Unknown format'
                  : '.${extension.toUpperCase()}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          );
        }).toList(),
      ),
    );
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
    final imageExtensions = _activeOperations
        .map((op) => op.originalExtension.toLowerCase().trim())
        .where((ext) => CompressionFormatRegistry.getCategory(ext) == 'Images')
        .toSet();

    final hasQualityFormat = _categorySupportsControl(
      'Images',
      CompressionControl.quality,
    );

    final hasJpeg = imageExtensions.any({'jpg', 'jpeg'}.contains);

    final hasPng = imageExtensions.contains('png');
    final hasWebp = imageExtensions.contains('webp');
    final hasGif = imageExtensions.contains('gif');
    final hasHeic = imageExtensions.contains('heic');
    final hasBmp = imageExtensions.contains('bmp');
    final hasIco = imageExtensions.contains('ico');
    final hasTiff =
        imageExtensions.contains('tif') || imageExtensions.contains('tiff');
    final canResize = _categorySupportsControl(
      'Images',
      CompressionControl.maxDimensions,
    );

    final widgets = <Widget>[];

    if (hasQualityFormat) {
      final applicableFormats = [
        if (imageExtensions.contains('jpg') || imageExtensions.contains('jpeg'))
          'JPEG',
        if (hasWebp) 'WebP',
        if (hasHeic) 'HEIC',
        if (hasGif) 'GIF palette',
      ].join(' / ');

      widgets.add(
        _sliderRow(
          'Quality ($applicableFormats)',
          imageQuality,
          1,
          100,
          '${imageQuality.toInt()}%',
          (val) {
            setState(() {
              imageQuality = val;
              _markCustom();
            });
          },
        ),
      );
    }

    if (hasPng) {
      widgets.add(
        _imageInfo(
          'PNG uses lossless re-encoding. The quality slider does not apply. '
          'Transparency, ICC profiles and readable text metadata are retained; '
          'EXIF preservation is not guaranteed.',
        ),
      );
    }

    if (canResize) {
      widgets.add(
        _dropdownRow(
          'Resize Strategy',
          imageResize,
          ['Original', '75%', '50%'],
          (val) {
            if (val != null) {
              setState(() {
                imageResize = val;
                _markCustom();
              });
            }
          },
        ),
      );
    }

    if (hasJpeg) {
      widgets.add(
        _toggleRow('Preserve JPEG EXIF', imagePreserveMetadata, (val) {
          setState(() {
            imagePreserveMetadata = val;
            _markCustom();
          });
        }),
      );
    }

    if (hasGif) {
      widgets.add(
        _imageInfo(
          'GIF quality controls palette colours. Animation timing, '
          'loop count and transparency are preserved.',
        ),
      );
    }

    if (hasWebp) {
      widgets.add(
        _imageInfo(
          'Static WebP images are compressed. Animated WebP is retained '
          'unchanged because the current encoder cannot safely re-encode '
          'its animation.',
        ),
      );
    }

    if (hasHeic) {
      widgets.add(
        _imageInfo(
          'HEIC encoding requires Android 9+ and compatible device hardware. '
          'Metadata is not preserved by the current native encoder.',
        ),
      );
    }

    if (hasBmp) {
      widgets.add(
        _imageInfo(
          'BMP has limited compression options. Only resizing is offered.',
        ),
      );
    }

    if (hasIco) {
      widgets.add(
        _imageInfo(
          'ICO keeps all original embedded icon sizes. Resizing is disabled.',
        ),
      );
    }

    if (hasTiff) {
      widgets.add(
        _imageInfo(
          'TIFF pages are preserved. The current encoder is uncompressed, '
          'so resizing is the only supported size-reduction operation.',
        ),
      );
    }

    return widgets;
  }

  Widget _imageInfo(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context).colorScheme.secondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildVideoConfig() {
    final widgets = <Widget>[];

    if (_categorySupportsControl('Videos', CompressionControl.maxDimensions)) {
      widgets.add(
        _dropdownRow(
          'Maximum Resolution',
          videoResolution,
          ['Original', '1080p', '720p', '480p'],
          (val) {
            if (val != null) {
              setState(() {
                videoResolution = val;
                _markCustom();
              });
            }
          },
        ),
      );
    }

    if (_categorySupportsControl('Videos', CompressionControl.quality)) {
      widgets.add(
        _sliderRow(
          'Video Quality',
          videoQuality,
          1,
          51,
          'CRF ${videoQuality.toInt()}',
          (val) {
            setState(() {
              videoQuality = val;
              _markCustom();
            });
          },
        ),
      );
    }

    widgets.add(
      _videoInfo(
        'Lower CRF means higher quality and larger files. '
        'Resolution is a maximum limit, so smaller videos are never enlarged. '
        'Original frame timing is retained. Audio tracks are copied when '
        'compatible with the container, otherwise they are re-encoded '
        'automatically. Compatible embedded subtitles and MKV attachments '
        'are retained.',
      ),
    );

    return widgets;
  }

  List<Widget> _buildAudioConfig() {
    final hasLossyAudio = _categorySupportsControl(
      'Audio',
      CompressionControl.bitrate,
    );

    final hasFlac = _categorySupportsControl(
      'Audio',
      CompressionControl.compressionLevel,
    );

    final hasWav = _categorySupportsControl(
      'Audio',
      CompressionControl.encodingMode,
    );

    final widgets = <Widget>[];

    if (hasLossyAudio) {
      widgets.add(
        _dropdownRow(
          'Target Bitrate',
          audioBitrate,
          ['320 kbps', '256 kbps', '192 kbps', '128 kbps', '96 kbps'],
          (val) {
            if (val != null) {
              setState(() {
                audioBitrate = val;
                _markCustom();
              });
            }
          },
        ),
      );

      widgets.add(
        _audioInfo(
          'Bitrate applies to MP3, M4A and OGG. It does not apply to FLAC or WAV.',
        ),
      );
    }

    if (hasFlac) {
      widgets.add(
        _dropdownRow(
          'FLAC Compression Level',
          audioFlacCompressionLevel,
          ['0', '5', '8', '12'],
          (val) {
            if (val != null) {
              setState(() {
                audioFlacCompressionLevel = val;
                _markCustom();
              });
            }
          },
        ),
      );

      widgets.add(
        _audioInfo(
          'FLAC is lossless. Higher levels use more processing but may produce '
          'slightly smaller files. They do not reduce audio quality.',
        ),
      );
    }

    if (hasWav) {
      widgets.add(
        _dropdownRow('WAV Encoding', audioWavEncoding, ['PCM', 'ADPCM'], (val) {
          if (val != null) {
            setState(() {
              audioWavEncoding = val;
              _markCustom();
            });
          }
        }),
      );

      widgets.add(
        _audioInfo(
          'PCM preserves the original PCM encoding where possible and may not '
          'reduce file size. ADPCM is lossy but can produce considerably '
          'smaller WAV files.',
        ),
      );
    }

    widgets.add(
      _dropdownRow(
        'Sample Rate',
        audioSampleRate,
        ['Keep', '48kHz', '44.1kHz'],
        (val) {
          if (val != null) {
            setState(() {
              audioSampleRate = val;
              _markCustom();
            });
          }
        },
      ),
    );

    widgets.add(
      _dropdownRow(
        'Audio Channels',
        audioChannels,
        ['Keep', 'Stereo', 'Mono'],
        (val) {
          if (val != null) {
            setState(() {
              audioChannels = val;
              _markCustom();
            });
          }
        },
      ),
    );

    return widgets;
  }

  List<Widget> _buildPdfConfig() {
    return [
      _pdfInfo(
        'PDF compression uses structural optimization. '
        'Selectable text, page count, forms, bookmarks, annotations, '
        'links and attachments are checked after compression. '
        'Pages are never rasterized or downscaled. Metadata is preserved. '
        'Digitally signed PDFs are not supported because rewriting '
        'a signed document invalidates its signatures.',
      ),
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
