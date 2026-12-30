enum FileMediaType { image, video, audio, document, unknown }

class FormatRegistry {
  static const Map<String, List<String>> conversionRules = {
    // 🖼️ Images (Now with PDF layout formatting & OCR Text/Word capabilities)
    'png': [
      'jpg',
      'jpeg',
      'gif',
      'bmp',
      'ico',
      'webp',
      'tiff',
      'tif',
      'pdf',
      'txt',
      'docx',
    ],
    'jpg': [
      'png',
      'gif',
      'bmp',
      'ico',
      'webp',
      'tiff',
      'tif',
      'pdf',
      'txt',
      'docx',
    ],
    'jpeg': [
      'png',
      'gif',
      'bmp',
      'ico',
      'webp',
      'tiff',
      'tif',
      'pdf',
      'txt',
      'docx',
    ],
    'webp': [
      'png',
      'jpg',
      'jpeg',
      'gif',
      'bmp',
      'tiff',
      'tif',
      'pdf',
      'txt',
      'docx',
    ],
    'bmp': ['png', 'jpg', 'jpeg', 'gif', 'webp', 'pdf', 'txt', 'docx'],
    'ico': ['png', 'jpg', 'jpeg', 'pdf'],
    'tiff': ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'pdf', 'txt', 'docx'],
    'heic': ['png', 'jpg', 'jpeg', 'webp', 'pdf', 'txt', 'docx'],
    'tif': ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'pdf', 'txt', 'docx'],

    // 🎬 Animations
    'gif': ['png', 'jpg', 'jpeg', 'bmp', 'webp', 'mp4', 'mov', 'webm'],

    // 🎥 Video (Now with extraction pipelines for transcripts & subtitle document formats)
    'mp4': [
      'gif',
      'mov',
      'webm',
      'avi',
      'mkv',
      'mp3',
      'wav',
      'm4a',
      'flac',
      'ogg',
    ],
    'mov': [
      'mp4',
      'gif',
      'webm',
      'avi',
      'mkv',
      'mp3',
      'wav',
      'm4a',
      'flac',
      'ogg',
    ],
    'webm': ['mp4', 'mov', 'gif', 'avi', 'mkv', 'mp3', 'wav', 'ogg'],
    'avi': ['mp4', 'mov', 'gif', 'mkv', 'webm', 'mp3', 'wav'],
    'mkv': ['mp4', 'mov', 'gif', 'avi', 'webm', 'mp3', 'wav'],

    // 🎵 Audio (Now with speech-to-text processing for transcripts & subtitle documents)
    'mp3': ['wav', 'm4a', 'flac', 'ogg'],
    'wav': ['mp3', 'm4a', 'flac', 'ogg'],
    'm4a': ['mp3', 'wav', 'flac', 'ogg'],
    'flac': ['mp3', 'wav', 'm4a', 'ogg'],
    'ogg': ['mp3', 'wav', 'm4a', 'flac'],

    // 📄 Document / Markup / Data Sheets (Standard low-to-medium complexity structural layouts)
    'docx': ['pdf', 'txt'],
    'pdf': ['txt'],
    'txt': ['pdf', 'docx', 'html'],
    'html': ['pdf', 'txt'],
    'md': ['html', 'pdf', 'txt'],
    'mkd': ['html', 'pdf', 'txt'],
    'csv': ['xlsx', 'pdf', 'txt'],
    'xlsx': ['csv', 'pdf'],
    'srt': ['txt', 'vtt'],
    'vtt': ['txt', 'srt'],
  };

  static const Map<String, String> extensionToCategory = {
    // 🖼️ Images
    'png': 'image',
    'jpg': 'image',
    'jpeg': 'image',
    'webp': 'image',
    'gif': 'image',
    'bmp': 'image',
    'ico': 'image',
    'tiff': 'image',
    'heic': 'image',
    'tif': 'image',

    // 🎬 Video Formats
    'mp4': 'video',
    'mov': 'video',
    'webm': 'video',
    'avi': 'video',
    'mkv': 'video',

    // 🎵 Audio Formats
    'mp3': 'audio',
    'wav': 'audio',
    'm4a': 'audio',
    'flac': 'audio',
    'ogg': 'audio',

    // 📄 Document Formats (Including data sheets and subtitle scripts)
    'pdf': 'document',
    'docx': 'document',
    'txt': 'document',
    'html': 'document',
    'md': 'document',
    'mkd': 'document',
    'csv': 'document',
    'xlsx': 'document',
    'srt': 'document',
    'vtt': 'document',
  };

  /// Formats that have an implemented compression pipeline.
  /// Keep this list aligned with CompressionManager's explicit routing.
  static const Map<String, List<String>> compressionFormatsByCategory = {
    'image': ['png', 'jpg', 'jpeg', 'webp', 'heic', 'bmp', 'gif', 'ico', 'tiff', 'tif'],
    'video': ['mp4', 'mov', 'webm', 'avi', 'mkv'],
    'audio': ['mp3', 'wav', 'm4a', 'flac', 'ogg'],
    'pdf': ['pdf'],
  };

  static const List<String> compressionSupportedExtensions = [
    'png', 'jpg', 'jpeg', 'webp', 'heic', 'bmp', 'gif', 'ico', 'tiff', 'tif',
    'mp4', 'mov', 'webm', 'avi', 'mkv',
    'mp3', 'wav', 'm4a', 'flac', 'ogg',
    'pdf',
  ];

  static List<String> get conversionSupportedExtensions =>
      conversionRules.keys.toList(growable: false);

  static String normalizeExtension(String extension) =>
      extension.toLowerCase().replaceAll('.', '').trim();

  static bool isCompressionSupported(String extension) =>
      compressionSupportedExtensions.contains(normalizeExtension(extension));

  static bool isSupported(String extension) {
    return FormatRegistry.conversionRules.containsKey(
      extension.toLowerCase().trim(),
    );
  }

  static List<String> getAvailableTargets(String extension) {
    return conversionRules[extension.toLowerCase().trim()] ?? [];
  }

  static Map<String, List<String>> getCategorizedTargets(List<String> targets) {
    final Map<String, List<String>> categorized = {};

    for (var target in targets) {
      final category =
          extensionToCategory[target.toLowerCase().trim()] ?? 'Other';

      if (!categorized.containsKey(category)) {
        categorized[category] = [];
      }
      categorized[category]!.add(target.toUpperCase());
    }
    return categorized;
  }

  static String getMediaType(String extension) {
    return extensionToCategory[extension.toLowerCase().trim()] ?? 'unknown';
  }

  static FileMediaType getMediaTypeEnum(String extension) {
    final categoryString = extensionToCategory[extension.toLowerCase().trim()];

    switch (categoryString) {
      case 'image':
        return FileMediaType.image;
      case 'video':
        return FileMediaType.video;
      case 'audio':
        return FileMediaType.audio;
      case 'document':
        return FileMediaType.document;
      default:
        return FileMediaType.unknown;
    }
  }

  static List<String> getCommonTargets(List<String> extensions) {
    if (extensions.isEmpty) return [];

    final Set<String> combinedTargets = {};

    for (var ext in extensions) {
      final targets = getAvailableTargets(ext);
      combinedTargets.addAll(targets);
    }

    return combinedTargets.toList()..sort();
  }
}
