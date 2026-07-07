import 'dart:io';
import 'package:flutter_image_compress/flutter_image_compress.dart';

class ImageCompressors {
  static Future<File> compressImageFormat({
    required String filePath,
    required String outputPath,
    required String extension, // 🚀 Added to preserve native type mapping
    required int quality,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.2);

    final cleanExt = extension.toLowerCase().replaceAll('.', '').trim();

    // 🚀 Map out matching format tokens to prevent target format conversion
    CompressFormat nativeFormat = CompressFormat.jpeg;
    if (cleanExt == 'png') nativeFormat = CompressFormat.png;
    if (cleanExt == 'webp') nativeFormat = CompressFormat.webp;
    if (cleanExt == 'heic') nativeFormat = CompressFormat.heic;

    print("QUALITY: $quality");

    final XFile? result = await FlutterImageCompress.compressAndGetFile(
      filePath,
      outputPath,
      quality: quality,
      format: nativeFormat,
    );

    if (result == null) {
      throw Exception("Native pipeline failed to optimize image structure.");
    }

    onProgress(1.0);
    return File(result.path);
  }
}
