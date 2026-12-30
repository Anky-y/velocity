enum CompressionMethod { lossy, lossless, structural, limited }

enum CompressionControl {
  quality,
  bitrate,
  compressionLevel,
  maxDimensions,
  optimization,
  encodingMode,
}

enum CompressionProperty {
  transparency,
  animation,
  pageCount,
  iconSizes,
  frameRate,
  audioStreams,
  audioChannels,
  sampleRate,
  selectableTextAndVectors,
  interactivePdfFeatures,
}

enum CompressionFeature {
  deviceDependentEncoder,
  audioStreamPassthroughMayBePossible,
}

class CompressionFormatCapabilities {
  final String category;
  final Set<CompressionMethod> methods;
  final Set<CompressionControl> controls;
  final Set<CompressionProperty> mustPreserve;
  final Set<CompressionFeature> features;
  final String? limitation;

  const CompressionFormatCapabilities({
    required this.category,
    required this.methods,
    required this.controls,
    this.mustPreserve = const {},
    this.features = const {},
    this.limitation,
  });

  bool supportsControl(CompressionControl control) {
    return controls.contains(control);
  }

  bool mustPreserveProperty(CompressionProperty property) {
    return mustPreserve.contains(property);
  }

  bool hasFeature(CompressionFeature feature) {
    return features.contains(feature);
  }
}

class CompressionFormatRegistry {
  static const Map<String, List<String>> supportedFormats = {
    'Images': [
      'jpg',
      'jpeg',
      'png',
      'webp',
      'heic',
      'gif',
      'bmp',
      'ico',
      'tiff',
      'tif',
    ],
    'Videos': ['mp4', 'mov', 'webm', 'avi', 'mkv'],
    'Audio': ['mp3', 'wav', 'm4a', 'flac', 'ogg'],
    'Documents': ['pdf'],
  };

  // These describe the intended compression contract for each format.
  // They are not proof that the current compressor already implements
  // every declared capability or preservation requirement.
  static const Map<String, CompressionFormatCapabilities> capabilities = {
    // IMAGES
    'jpg': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
    ),

    'jpeg': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
    ),

    'png': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.lossless},
      controls: {
        CompressionControl.optimization,
        CompressionControl.maxDimensions,
      },
      mustPreserve: {
        CompressionProperty.transparency,
        CompressionProperty.animation,
      },
    ),

    'webp': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.lossy, CompressionMethod.lossless},
      controls: {
        CompressionControl.quality,
        CompressionControl.optimization,
        CompressionControl.maxDimensions,
      },
      mustPreserve: {
        CompressionProperty.transparency,
        CompressionProperty.animation,
      },
    ),

    'heic': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
      features: {CompressionFeature.deviceDependentEncoder},
      limitation:
          'Encoding availability depends on device and Android support.',
    ),

    'gif': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.lossy, CompressionMethod.lossless},
      controls: {
        CompressionControl.quality,
        CompressionControl.optimization,
        CompressionControl.maxDimensions,
      },
      mustPreserve: {
        CompressionProperty.animation,
        CompressionProperty.transparency,
      },
    ),

    'bmp': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.limited},
      controls: {CompressionControl.maxDimensions},
      limitation:
          'Same-format compression options are limited. Resizing is the primary size-reduction option.',
    ),

    'ico': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.lossy, CompressionMethod.lossless},
      controls: {CompressionControl.optimization},
      mustPreserve: {
        CompressionProperty.iconSizes,
        CompressionProperty.transparency,
      },
    ),

    'tiff': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.limited},
      controls: {CompressionControl.maxDimensions},
      mustPreserve: {
        CompressionProperty.pageCount,
        CompressionProperty.transparency,
      },
      limitation:
          'Page-preserving resizing only. The current TIFF encoder writes uncompressed data.',
    ),

    'tif': CompressionFormatCapabilities(
      category: 'Images',
      methods: {CompressionMethod.limited},
      controls: {CompressionControl.maxDimensions},
      mustPreserve: {
        CompressionProperty.pageCount,
        CompressionProperty.transparency,
      },
      limitation:
          'Page-preserving resizing only. The current TIFF encoder writes uncompressed data.',
    ),

    // VIDEOS
    'mp4': CompressionFormatCapabilities(
      category: 'Videos',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
      mustPreserve: {
        CompressionProperty.frameRate,
        CompressionProperty.audioStreams,
      },
      features: {CompressionFeature.audioStreamPassthroughMayBePossible},
    ),

    'mov': CompressionFormatCapabilities(
      category: 'Videos',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
      mustPreserve: {
        CompressionProperty.frameRate,
        CompressionProperty.audioStreams,
      },
      features: {CompressionFeature.audioStreamPassthroughMayBePossible},
    ),

    'webm': CompressionFormatCapabilities(
      category: 'Videos',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
      mustPreserve: {
        CompressionProperty.frameRate,
        CompressionProperty.audioStreams,
      },
      features: {CompressionFeature.audioStreamPassthroughMayBePossible},
    ),

    'avi': CompressionFormatCapabilities(
      category: 'Videos',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
      mustPreserve: {
        CompressionProperty.frameRate,
        CompressionProperty.audioStreams,
      },
      features: {CompressionFeature.audioStreamPassthroughMayBePossible},
      limitation:
          'Audio passthrough depends on AVI container and codec compatibility.',
    ),

    'mkv': CompressionFormatCapabilities(
      category: 'Videos',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.quality, CompressionControl.maxDimensions},
      mustPreserve: {
        CompressionProperty.frameRate,
        CompressionProperty.audioStreams,
      },
      features: {CompressionFeature.audioStreamPassthroughMayBePossible},
    ),

    // AUDIO
    'mp3': CompressionFormatCapabilities(
      category: 'Audio',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.bitrate},
      mustPreserve: {
        CompressionProperty.audioChannels,
        CompressionProperty.sampleRate,
      },
    ),

    'm4a': CompressionFormatCapabilities(
      category: 'Audio',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.bitrate},
      mustPreserve: {
        CompressionProperty.audioChannels,
        CompressionProperty.sampleRate,
      },
    ),

    'ogg': CompressionFormatCapabilities(
      category: 'Audio',
      methods: {CompressionMethod.lossy},
      controls: {CompressionControl.bitrate},
      mustPreserve: {
        CompressionProperty.audioChannels,
        CompressionProperty.sampleRate,
      },
    ),

    'flac': CompressionFormatCapabilities(
      category: 'Audio',
      methods: {CompressionMethod.lossless},
      controls: {CompressionControl.compressionLevel},
      mustPreserve: {
        CompressionProperty.audioChannels,
        CompressionProperty.sampleRate,
      },
    ),

    'wav': CompressionFormatCapabilities(
      category: 'Audio',
      methods: {CompressionMethod.lossy, CompressionMethod.lossless},
      controls: {CompressionControl.encodingMode},
      mustPreserve: {
        CompressionProperty.audioChannels,
        CompressionProperty.sampleRate,
      },
    ),

    // DOCUMENTS
    'pdf': CompressionFormatCapabilities(
      category: 'Documents',
      methods: {CompressionMethod.structural},
      controls: {CompressionControl.optimization},
      mustPreserve: {
        CompressionProperty.pageCount,
        CompressionProperty.selectableTextAndVectors,
        CompressionProperty.interactivePdfFeatures,
      },
    ),
  };

  static Set<String> get allExtensions =>
      supportedFormats.values.expand((formats) => formats).toSet();

  static Set<String> get extensionsMissingCapabilities =>
      allExtensions.difference(capabilities.keys.toSet());

  static bool isSupported(String extension) {
    return allExtensions.contains(
      extension.toLowerCase().replaceFirst('.', '').trim(),
    );
  }

  static String? getCategory(String extension) {
    final ext = extension.toLowerCase().replaceFirst('.', '').trim();

    for (final entry in supportedFormats.entries) {
      if (entry.value.contains(ext)) {
        return entry.key;
      }
    }

    return null;
  }

  static CompressionFormatCapabilities? getCapabilities(String extension) {
    final ext = extension.toLowerCase().replaceFirst('.', '').trim();

    return capabilities[ext];
  }
}
