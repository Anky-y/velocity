import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'dart:io';
import 'package:flutter/services.dart';

class ImageConverters {
  /// Encodes a decoded image into the requested output format.
  ///
  /// The ImageProcessingEngine supplies the first frame/page.
  /// Animated GIF -> video conversions are handled separately by FFmpeg.
  static List<int> convertImageFormat(
    img.Image decodedImage,
    String targetExtension,
  ) {
    final cleanTarget = targetExtension
        .toLowerCase()
        .replaceAll('.', '')
        .trim();

    switch (cleanTarget) {
      case 'jpg':
      case 'jpeg':
        return img.encodeJpg(decodedImage, quality: 85);

      case 'png':
        return img.encodePng(decodedImage);

      case 'gif':
        return img.encodeGif(decodedImage, singleFrame: true);

      case 'bmp':
        return img.encodeBmp(decodedImage);

      case 'ico':
        final resizedImage =
            decodedImage.width > 256 || decodedImage.height > 256
            ? img.copyResize(
                decodedImage,
                width: decodedImage.width >= decodedImage.height ? 256 : null,
                height: decodedImage.height > decodedImage.width ? 256 : null,
              )
            : decodedImage;

        return img.encodeIco(resizedImage);

      case 'webp':
        return img.encodeWebP(decodedImage);

      case 'tif':
      case 'tiff':
        return img.encodeTiff(decodedImage, singleFrame: true);

      default:
        throw Exception(
          "Format '$cleanTarget' is not supported by the image encoder.",
        );
    }
  }

  static const MethodChannel _channel = MethodChannel('velocity/media_store');

  static Future<List<int>> decodeHeicToPngBytes(String filePath) async {
    debugPrint('[HEIC] Requesting native decode: $filePath');

    try {
      final pngPath = await _channel.invokeMethod<String>('decodeHeicToPng', {
        'path': filePath,
      });

      debugPrint('[HEIC] Android returned: $pngPath');

      if (pngPath == null || pngPath.isEmpty) {
        throw Exception('Android returned an invalid PNG path.');
      }

      final pngFile = File(pngPath);

      try {
        if (!await pngFile.exists()) {
          throw Exception('Decoded PNG file does not exist.');
        }

        final bytes = await pngFile.readAsBytes();

        debugPrint('[HEIC] PNG loaded: ${bytes.length} bytes');

        return bytes;
      } finally {
        if (await pngFile.exists()) {
          await pngFile.delete();
        }
      }
    } catch (e, stackTrace) {
      debugPrint('[HEIC] DECODING FAILED: $e');
      debugPrint('$stackTrace');
      rethrow;
    }
  }
}
