import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

import 'package:velocity/models/operation_failure.dart';

class ImageCompressors {
  static const MethodChannel _nativeImageChannel = MethodChannel(
    'velocity/media_store',
  );

  static Future<File> compressImageFormat({
    required String filePath,
    required String outputPath,
    required String extension,
    required int quality,
    required String resizeStrategy,
    required bool preserveMetadata,
    required void Function(double) onProgress,
  }) async {
    final ext = extension.toLowerCase().replaceFirst('.', '').trim();

    if (!{
      'jpg',
      'jpeg',
      'png',
      'webp',
      'heic',
      'gif',
      'bmp',
      'ico',
      'tif',
      'tiff',
    }.contains(ext)) {
      throw UnsupportedError('Unsupported image format: .$ext');
    }

    final source = File(filePath);

    if (!await source.exists()) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.source,
          code: 'image_source_missing',
          message: "Couldn't find the original image.",
        ),
      );
    }

    final sourceBytes = await source.readAsBytes();

    if (sourceBytes.isEmpty) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.source,
          code: 'image_source_empty',
          message: 'The image file is empty.',
        ),
      );
    }

    onProgress(0.05);

    final factor = _getResizeFactor(resizeStrategy);

    // HEIC requires native decoding to read its actual dimensions.
    if (ext == 'heic') {
      return _compressHeic(
        filePath: filePath,
        outputPath: outputPath,
        quality: quality,
        resizeFactor: factor,
        onProgress: onProgress,
      );
    }

    final sourceImage = _decodeImage(sourceBytes, ext);

    if (sourceImage == null) {
      throw OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.source,
          code: 'image_decode_failed',
          message: "Couldn't read this .$ext image.",
        ),
      );
    }

    onProgress(0.2);

    // The installed image package has no animated WebP encoder.
    // Retain the original bytes instead of flattening the animation.
    if (ext == 'webp' && sourceImage.numFrames > 1) {
      return _copyOriginalToOutput(
        sourceBytes: sourceBytes,
        outputPath: outputPath,
        extension: ext,
        expectedImage: sourceImage,
        onProgress: onProgress,
      );
    }

    // BMP and TIFF have no useful quality-based compression in our
    // selected encoder. Don't re-encode them unless the user resizes.
    if ((ext == 'bmp' || ext == 'tif' || ext == 'tiff') && factor >= 1.0) {
      return _copyOriginalToOutput(
        sourceBytes: sourceBytes,
        outputPath: outputPath,
        extension: ext,
        expectedImage: sourceImage,
        onProgress: onProgress,
      );
    }

    onProgress(0.3);

    switch (ext) {
      case 'jpg':
      case 'jpeg':
      case 'webp':
        return _compressNativeFormat(
          filePath: filePath,
          outputPath: outputPath,
          extension: ext,
          quality: quality,
          sourceWidth: sourceImage.width,
          sourceHeight: sourceImage.height,
          resizeFactor: factor,
          preserveMetadata: preserveMetadata && (ext == 'jpg' || ext == 'jpeg'),
          onProgress: onProgress,
        );

      case 'png':
        return _compressPng(
          image: _resizeAllFrames(sourceImage, factor),
          outputPath: outputPath,
          onProgress: onProgress,
        );

      case 'gif':
        final rgbaImage = _convertFramesToRgba(sourceImage);

        return _compressGif(
          image: _resizeAllFrames(rgbaImage, factor),
          quality: quality,
          outputPath: outputPath,
          onProgress: onProgress,
        );

      case 'bmp':
        return _compressBmp(
          image: _resizeAllFrames(sourceImage, factor),
          outputPath: outputPath,
          onProgress: onProgress,
        );

      case 'ico':
        // ICO dimensions are intentionally not resized.
        // Every embedded icon size must remain available.
        return _compressIco(
          image: sourceImage,
          outputPath: outputPath,
          onProgress: onProgress,
        );

      case 'tif':
      case 'tiff':
        return _compressTiff(
          image: _resizeAllFrames(sourceImage, factor),
          outputPath: outputPath,
          extension: ext,
          onProgress: onProgress,
        );

      default:
        throw UnsupportedError('Unsupported image format: .$ext');
    }
  }

  // ============================================================
  // NATIVE JPEG / WEBP
  // ============================================================

  static Future<File> _compressNativeFormat({
    required String filePath,
    required String outputPath,
    required String extension,
    required int quality,
    required int sourceWidth,
    required int sourceHeight,
    required double resizeFactor,
    required bool preserveMetadata,
    required void Function(double) onProgress,
  }) async {
    final target = _scaledDimensions(sourceWidth, sourceHeight, resizeFactor);

    final format = extension == 'webp'
        ? CompressFormat.webp
        : CompressFormat.jpeg;

    onProgress(0.45);

    try {
      final result = await FlutterImageCompress.compressAndGetFile(
        filePath,
        outputPath,
        quality: quality.clamp(1, 100).toInt(),
        minWidth: target.width,
        minHeight: target.height,
        format: format,

        // flutter_image_compress 2.4.0 documents keepExif for JPEG.
        // Do not claim metadata preservation for WebP here.
        keepExif:
            preserveMetadata && (extension == 'jpg' || extension == 'jpeg'),
      );

      if (result == null) {
        throw Exception('The native image encoder returned no output.');
      }

      final output = File(result.path);

      await _validateOutput(
        output: output,
        extension: extension,
        expectedWidth: target.width,
        expectedHeight: target.height,
      );

      onProgress(1.0);

      return output;
    } catch (error) {
      await _deleteFileIfExists(File(outputPath));

      rethrow;
    }
  }

  // ============================================================
  // HEIC
  // ============================================================

  static Future<File> _compressHeic({
    required String filePath,
    required String outputPath,
    required int quality,
    required double resizeFactor,
    required void Function(double) onProgress,
  }) async {
    final sourceDimensions = await _readHeicDimensions(filePath);

    final target = _scaledDimensions(
      sourceDimensions.width,
      sourceDimensions.height,
      resizeFactor,
    );

    onProgress(0.4);

    try {
      final result = await FlutterImageCompress.compressAndGetFile(
        filePath,
        outputPath,
        quality: quality.clamp(1, 100).toInt(),
        minWidth: target.width,
        minHeight: target.height,
        format: CompressFormat.heic,
        keepExif: false,
      );

      if (result == null) {
        throw Exception('The HEIC encoder returned no output.');
      }

      final output = File(result.path);

      await _validateOutput(
        output: output,
        extension: 'heic',
        expectedWidth: target.width,
        expectedHeight: target.height,
      );

      onProgress(1.0);

      return output;
    } catch (error) {
      await _deleteFileIfExists(File(outputPath));

      if (error is OperationFailureException) {
        rethrow;
      }

      throw OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.compatibility,
          code: 'heic_encoder_unavailable',
          message: 'This device could not create a HEIC image.',
          technicalDetails: error.toString(),
        ),
      );
    }
  }

  static Future<({int width, int height})> _readHeicDimensions(
    String path,
  ) async {
    try {
      final result = await _nativeImageChannel.invokeMapMethod<String, dynamic>(
        'getImageDimensions',
        {'path': path},
      );

      final width = result?['width'];
      final height = result?['height'];

      if (width is! int || height is! int || width <= 0 || height <= 0) {
        throw Exception('Native HEIC dimensions were invalid.');
      }

      return (width: width, height: height);
    } catch (error) {
      throw OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.compatibility,
          code: 'heic_dimension_read_failed',
          message: 'This device could not read the HEIC image dimensions.',
          technicalDetails: error.toString(),
        ),
      );
    }
  }

  // ============================================================
  // PNG
  // ============================================================

  static Future<File> _compressPng({
    required img.Image image,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.55);

    // PNG is lossless. Quality settings do not apply.
    // Level 9 uses maximum zlib compression.
    final bytes = img.encodePng(image, level: 9, singleFrame: false);

    return _writeAndValidate(
      bytes: bytes,
      outputPath: outputPath,
      extension: 'png',
      expectedImage: image,
      onProgress: onProgress,
    );
  }

  // ============================================================
  // GIF
  // ============================================================

  static Future<File> _compressGif({
    required img.Image image,
    required int quality,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.55);

    final colorCount = _gifColorCount(quality);

    final encoder = img.GifEncoder(numColors: colorCount, samplingFactor: 10);

    final bytes = encoder.encode(image);

    return _writeAndValidate(
      bytes: bytes,
      outputPath: outputPath,
      extension: 'gif',
      expectedImage: image,
      onProgress: onProgress,
    );
  }

  static int _gifColorCount(int quality) {
    if (quality >= 90) return 256;
    if (quality >= 75) return 192;
    if (quality >= 50) return 128;
    if (quality >= 25) return 64;
    return 32;
  }

  // ============================================================
  // BMP
  // ============================================================

  static Future<File> _compressBmp({
    required img.Image image,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.55);

    final bytes = img.encodeBmp(image);

    return _writeAndValidate(
      bytes: bytes,
      outputPath: outputPath,
      extension: 'bmp',
      expectedImage: image,
      onProgress: onProgress,
    );
  }

  // ============================================================
  // ICO
  // ============================================================

  static Future<File> _compressIco({
    required img.Image image,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.55);

    final bytes = img.encodeIco(image, singleFrame: false);

    return _writeAndValidate(
      bytes: bytes,
      outputPath: outputPath,
      extension: 'ico',
      expectedImage: image,
      onProgress: onProgress,
    );
  }

  // ============================================================
  // TIFF
  // ============================================================

  static Future<File> _compressTiff({
    required img.Image image,
    required String outputPath,
    required String extension,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.55);

    // The upgraded image package writes the frames as TIFF pages.
    // Its TIFF encoder is still uncompressed, so resizing is the
    // meaningful size-reduction operation here.
    final bytes = img.encodeTiff(image, singleFrame: false);

    return _writeAndValidate(
      bytes: bytes,
      outputPath: outputPath,
      extension: extension,
      expectedImage: image,
      onProgress: onProgress,
    );
  }

  // ============================================================
  // FRAME RESIZING
  // ============================================================

  static img.Image _resizeAllFrames(img.Image source, double factor) {
    if (factor >= 1.0) {
      return source;
    }

    final sourceFrames = source.frames.isEmpty
        ? <img.Image>[source]
        : source.frames;

    final resizedFrames = <img.Image>[];

    for (final frame in sourceFrames) {
      final width = math.max(1, (frame.width * factor).round()).toInt();

      final height = math.max(1, (frame.height * factor).round()).toInt();

      final resized =
          img.copyResize(
              frame,
              width: width,
              height: height,
              interpolation: img.Interpolation.average,
            )
            ..frameDuration = frame.frameDuration
            ..frameType = source.frameType
            ..loopCount = source.loopCount;

      resizedFrames.add(resized);
    }

    return _rebuildFrames(source, resizedFrames);
  }

  static img.Image _convertFramesToRgba(img.Image source) {
    final sourceFrames = source.frames.isEmpty
        ? <img.Image>[source]
        : source.frames;

    final convertedFrames = <img.Image>[];

    for (final frame in sourceFrames) {
      final converted = frame.convert(numChannels: 4, noAnimation: true)
        ..frameDuration = frame.frameDuration
        ..frameType = source.frameType
        ..loopCount = source.loopCount;

      convertedFrames.add(converted);
    }

    return _rebuildFrames(source, convertedFrames);
  }

  static img.Image _rebuildFrames(img.Image source, List<img.Image> frames) {
    if (frames.isEmpty) {
      throw Exception('No image frames were available.');
    }

    final output = frames.first
      ..frameType = source.frameType
      ..loopCount = source.loopCount
      ..frameDuration = source.frameDuration
      ..frameIndex = 0;

    for (var i = 1; i < frames.length; i++) {
      output.addFrame(frames[i]);
    }

    return output;
  }

  // ============================================================
  // FORMAT DECODING
  // ============================================================

  static img.Image? _decodeImage(Uint8List bytes, String extension) {
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return img.decodeJpg(bytes);

      case 'png':
        return img.decodePng(bytes);

      case 'webp':
        return img.decodeWebP(bytes);

      case 'gif':
        return img.decodeGif(bytes);

      case 'bmp':
        return img.decodeBmp(bytes);

      case 'ico':
        return img.decodeIco(bytes);

      case 'tif':
      case 'tiff':
        return img.decodeTiff(bytes);

      default:
        return null;
    }
  }

  // ============================================================
  // OUTPUT WRITING AND VALIDATION
  // ============================================================

  static Future<File> _writeAndValidate({
    required List<int> bytes,
    required String outputPath,
    required String extension,
    required img.Image expectedImage,
    required void Function(double) onProgress,
  }) async {
    final output = File(outputPath);

    try {
      await output.writeAsBytes(bytes, flush: true);

      await _validateOutput(
        output: output,
        extension: extension,
        expectedImage: expectedImage,
      );

      onProgress(1.0);

      return output;
    } catch (error) {
      await _deleteFileIfExists(output);
      rethrow;
    }
  }

  static Future<File> _copyOriginalToOutput({
    required Uint8List sourceBytes,
    required String outputPath,
    required String extension,
    required img.Image expectedImage,
    required void Function(double) onProgress,
  }) async {
    final output = File(outputPath);

    try {
      await output.writeAsBytes(sourceBytes, flush: true);

      await _validateOutput(
        output: output,
        extension: extension,
        expectedImage: expectedImage,
      );

      onProgress(1.0);

      // CompressionManager will compare the sizes and return noSavings.
      return output;
    } catch (error) {
      await _deleteFileIfExists(output);
      rethrow;
    }
  }

  static Future<void> _validateOutput({
    required File output,
    required String extension,
    img.Image? expectedImage,
    int? expectedWidth,
    int? expectedHeight,
  }) async {
    if (!await output.exists() || await output.length() == 0) {
      throw Exception('The image encoder produced an empty file.');
    }

    final bytes = await output.readAsBytes();

    if (extension == 'heic') {
      if (!_hasHeicSignature(bytes)) {
        throw Exception('The output is not a valid HEIC container.');
      }

      final dimensions = await _readHeicDimensions(output.path);

      if (dimensions.width <= 0 || dimensions.height <= 0) {
        throw Exception('The HEIC output could not be decoded.');
      }

      if (expectedWidth != null && expectedHeight != null) {
        if (!_dimensionsMatch(
          dimensions.width,
          dimensions.height,
          expectedWidth,
          expectedHeight,
          allowRotation: true,
        )) {
          throw Exception('The HEIC output dimensions are incorrect.');
        }
      }

      return;
    }

    final decoded = _decodeImage(bytes, extension);

    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      throw Exception('The output could not be decoded as .$extension.');
    }

    if (expectedImage != null) {
      if (decoded.numFrames != expectedImage.numFrames) {
        throw Exception(
          'The output did not preserve the original frame/page count.',
        );
      }

      for (var i = 0; i < expectedImage.numFrames; i++) {
        final originalFrame = expectedImage.frames[i];
        final outputFrame = decoded.frames[i];

        if (originalFrame.width != outputFrame.width ||
            originalFrame.height != outputFrame.height) {
          throw Exception('Image frame $i has unexpected dimensions.');
        }
      }

      if (_hasTransparency(expectedImage) && !_hasTransparency(decoded)) {
        throw Exception('The output did not preserve transparency.');
      }

      if (extension == 'gif' || extension == 'png') {
        if (decoded.loopCount != expectedImage.loopCount) {
          throw Exception(
            'The output did not preserve the animation loop count.',
          );
        }

        for (var i = 0; i < expectedImage.numFrames; i++) {
          final originalDuration = expectedImage.frames[i].frameDuration;
          final outputDuration = decoded.frames[i].frameDuration;

          // GIF stores delays in centiseconds, so allow 10 ms rounding.
          if ((originalDuration - outputDuration).abs() > 10) {
            throw Exception('The output did not preserve frame timing.');
          }
        }
      }
    }

    if (expectedWidth != null && expectedHeight != null) {
      if (!_dimensionsMatch(
        decoded.width,
        decoded.height,
        expectedWidth,
        expectedHeight,
        allowRotation: true,
      )) {
        throw Exception(
          'The output dimensions do not match the requested size.',
        );
      }
    }
  }

  static bool _dimensionsMatch(
    int actualWidth,
    int actualHeight,
    int expectedWidth,
    int expectedHeight, {
    bool allowRotation = false,
  }) {
    bool close(int a, int b) => (a - b).abs() <= 2;

    final normal =
        close(actualWidth, expectedWidth) &&
        close(actualHeight, expectedHeight);

    if (!allowRotation) return normal;

    final rotated =
        close(actualWidth, expectedHeight) &&
        close(actualHeight, expectedWidth);

    return normal || rotated;
  }

  static bool _hasTransparency(img.Image image) {
    for (final frame in image.frames) {
      for (final pixel in frame) {
        if (pixel.aNormalized < 1.0) {
          return true;
        }
      }
    }

    return false;
  }

  static bool _hasHeicSignature(Uint8List bytes) {
    if (bytes.length < 16) return false;

    final ftyp = String.fromCharCodes(bytes.sublist(4, 8));

    if (ftyp != 'ftyp') return false;

    const acceptedBrands = {'heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'};

    final brands = <String>[String.fromCharCodes(bytes.sublist(8, 12))];

    for (var offset = 16; offset + 4 <= bytes.length; offset += 4) {
      brands.add(String.fromCharCodes(bytes.sublist(offset, offset + 4)));
    }

    return brands.any(acceptedBrands.contains);
  }

  // ============================================================
  // RESIZE HELPERS
  // ============================================================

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

  static ({int width, int height}) _scaledDimensions(
    int width,
    int height,
    double factor,
  ) {
    return (
      width: math.max(1, (width * factor).round()).toInt(),
      height: math.max(1, (height * factor).round()).toInt(),
    );
  }

  static Future<void> _deleteFileIfExists(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Cleanup must not hide the original compression failure.
    }
  }
}
