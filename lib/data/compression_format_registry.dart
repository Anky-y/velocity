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

  static Set<String> get allExtensions =>
      supportedFormats.values.expand((formats) => formats).toSet();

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
}
