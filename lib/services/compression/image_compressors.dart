import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

class ImageCompressors {
  static Future<File> compressImageFormat({
    required String filePath,
    required String outputPath,
    required String extension,
    required int quality,
    required String resizeStrategy,
    required bool preserveMetadata,
    required void Function(double) onProgress,
  }) async {
    final cleanExt = extension.toLowerCase().replaceAll('.', '').trim();

    final sourceFile = File(filePath);

    if (!await sourceFile.exists()) {
      throw Exception('Source image does not exist.');
    }

    final sourceBytes = await sourceFile.readAsBytes();

    onProgress(0.1);

    // HEIC is decoded by the native Android image pipeline.
    final isHeic = cleanExt == 'heic';

    img.Image? decoded;

    if (!isHeic) {
      decoded = img.decodeImage(sourceBytes);

      if (decoded == null) {
        throw Exception('Unable to decode the source image.');
      }
    }

    onProgress(0.2);

    // Determine target dimensions without changing aspect ratio.
    int? targetWidth;
    int? targetHeight;

    if (decoded != null) {
      final factor = _getResizeFactor(resizeStrategy);

      if (factor < 1.0) {
        targetWidth = math.max(1, (decoded.width * factor).round());

        targetHeight = math.max(1, (decoded.height * factor).round());

        decoded = img.copyResize(
          decoded,
          width: targetWidth,
          height: targetHeight,
          interpolation: img.Interpolation.average,
        );
      } else {
        targetWidth = decoded.width;
        targetHeight = decoded.height;
      }
    }

    onProgress(0.4);

    switch (cleanExt) {
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'webp':
      case 'heic':
        return _compressNativeFormat(
          filePath: filePath,
          outputPath: outputPath,
          extension: cleanExt,
          quality: quality,
          width: targetWidth,
          height: targetHeight,
          preserveMetadata: preserveMetadata,
          onProgress: onProgress,
        );

      case 'gif':
        return _compressGif(
          image: decoded!,
          outputPath: outputPath,
          onProgress: onProgress,
        );

      case 'bmp':
        return _compressBmp(
          image: decoded!,
          outputPath: outputPath,
          onProgress: onProgress,
        );

      case 'ico':
        return _compressIco(
          image: decoded!,
          outputPath: outputPath,
          onProgress: onProgress,
        );

      case 'tif':
      case 'tiff':
        return _compressTiff(
          image: decoded!,
          outputPath: outputPath,
          onProgress: onProgress,
        );

      default:
        throw UnsupportedError(
          'Image compression is not supported for .$cleanExt.',
        );
    }
  }

  static double _getResizeFactor(String strategy) {
    switch (strategy) {
      case '75%':
        return 0.75;

      case '50%':
        return 0.50;

      case 'Original':
      default:
        return 1.0;
    }
  }

  static Future<File> _compressNativeFormat({
    required String filePath,
    required String outputPath,
    required String extension,
    required int quality,
    required int? width,
    required int? height,
    required bool preserveMetadata,
    required void Function(double) onProgress,
  }) async {
    final CompressFormat format;

    switch (extension) {
      case 'jpg':
      case 'jpeg':
        format = CompressFormat.jpeg;
        break;

      case 'png':
        format = CompressFormat.png;
        break;

      case 'webp':
        format = CompressFormat.webp;
        break;

      case 'heic':
        format = CompressFormat.heic;
        break;

      default:
        throw UnsupportedError('Unsupported native image format.');
    }

    onProgress(0.5);

    // The plugin uses native platform encoders.
    // Keep EXIF only where the Android plugin supports it.
    final keepExif =
        preserveMetadata &&
        (extension == 'jpg' || extension == 'jpeg' || extension == 'png');

    final result = await FlutterImageCompress.compressAndGetFile(
      filePath,
      outputPath,
      quality: quality.clamp(1, 100),
      minWidth: width ?? 99999,
      minHeight: height ?? 99999,
      format: format,
      keepExif: keepExif,
    );

    if (result == null) {
      throw Exception('Native compression failed for .$extension.');
    }

    final output = File(result.path);

    if (!await output.exists() || await output.length() == 0) {
      throw Exception('Native compressor produced an empty file.');
    }

    await _validateOutputFormat(output, extension);

    onProgress(1.0);

    return output;
  }

  static Future<File> _compressGif({
    required img.Image image,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.6);

    final bytes = img.encodeGif(image, singleFrame: false, samplingFactor: 10);

    return _writeAndValidate(bytes, outputPath, 'gif', onProgress);
  }

  static Future<File> _compressBmp({
    required img.Image image,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.6);

    final bytes = img.encodeBmp(image);

    return _writeAndValidate(bytes, outputPath, 'bmp', onProgress);
  }

  static Future<File> _compressIco({
    required img.Image image,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.6);

    final bytes = img.encodeIco(image, singleFrame: false);

    return _writeAndValidate(bytes, outputPath, 'ico', onProgress);
  }

  static Future<File> _compressTiff({
    required img.Image image,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.6);

    final bytes = img.encodeTiff(image, singleFrame: false);

    final extension = outputPath.toLowerCase().endsWith('.tif')
        ? 'tif'
        : 'tiff';

    return _writeAndValidate(bytes, outputPath, extension, onProgress);
  }

  static Future<File> _writeAndValidate(
    List<int> bytes,
    String outputPath,
    String extension,
    void Function(double) onProgress,
  ) async {
    final output = File(outputPath);

    await output.writeAsBytes(bytes, flush: true);

    await _validateOutputFormat(output, extension);

    onProgress(1.0);

    return output;
  }

  static Future<void> _validateOutputFormat(File file, String extension) async {
    final bytes = await file
        .openRead(0, 16)
        .fold<List<int>>([], (previous, element) => previous..addAll(element));

    bool valid = false;

    switch (extension) {
      case 'jpg':
      case 'jpeg':
        valid =
            bytes.length >= 3 &&
            bytes[0] == 0xFF &&
            bytes[1] == 0xD8 &&
            bytes[2] == 0xFF;
        break;

      case 'png':
        valid =
            bytes.length >= 8 &&
            bytes[0] == 0x89 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x4E &&
            bytes[3] == 0x47;
        break;

      case 'webp':
        valid =
            bytes.length >= 12 &&
            String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
            String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
        break;

      case 'gif':
        valid =
            bytes.length >= 6 &&
            (String.fromCharCodes(bytes.sublist(0, 6)) == 'GIF87a' ||
                String.fromCharCodes(bytes.sublist(0, 6)) == 'GIF89a');
        break;

      case 'bmp':
        valid = bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D;
        break;

      case 'ico':
        valid =
            bytes.length >= 4 &&
            bytes[0] == 0 &&
            bytes[1] == 0 &&
            bytes[2] == 1 &&
            bytes[3] == 0;
        break;

      case 'tif':
      case 'tiff':
        valid =
            bytes.length >= 4 &&
            ((bytes[0] == 0x49 &&
                    bytes[1] == 0x49 &&
                    bytes[2] == 0x2A &&
                    bytes[3] == 0) ||
                (bytes[0] == 0x4D &&
                    bytes[1] == 0x4D &&
                    bytes[2] == 0 &&
                    bytes[3] == 0x2A));
        break;

      case 'heic':
        valid =
            bytes.length >= 12 &&
            String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp';
        break;
    }

    if (!valid) {
      await file.delete();
      throw Exception('Output validation failed. Expected .$extension data.');
    }
  }
}
