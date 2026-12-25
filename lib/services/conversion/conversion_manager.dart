import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/data/format_registry.dart';
import 'package:velocity/models/operation_failure.dart';
import 'package:velocity/services/conversion/document_converters.dart';
import 'image_converters.dart';
import 'video_audio_converters.dart'; // 🚀 Added import for the new video converter worker
import 'dart:async';

class ConversionManager {
  static Future<File> execute({
    required String filePath,
    required String fromExtension,
    required String targetExtension,
    required String? fileType,
    required void Function(double) onProgress,
  }) async {
    final cleanFrom = fromExtension.toLowerCase().replaceAll('.', '').trim();
    final cleanTarget = targetExtension
        .toLowerCase()
        .replaceAll('.', '')
        .trim();

    final sourceCategory = FormatRegistry.extensionToCategory[cleanFrom];
    final targetCategory = FormatRegistry.extensionToCategory[cleanTarget];

    if (sourceCategory == null || targetCategory == null) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.compatibility,
          code: 'unsupported_format',
          message: 'This file format is not supported.',
        ),
      );
    }

    // Validate the requested conversion against the registry.
    final allowedTargets = FormatRegistry.conversionRules[cleanFrom] ?? [];

    if (!allowedTargets.contains(cleanTarget)) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.compatibility,
          code: 'unsupported_conversion',
          message: 'This conversion is not supported.',
        ),
      );
    }

    final tempDir = Directory.systemTemp;
    final originalName = p.basenameWithoutExtension(filePath);
    final outputFileName = '${originalName}_converted.$cleanTarget';
    final outputPath = p.join(tempDir.path, outputFileName);

    // DOCUMENT CONVERSIONS
    if (sourceCategory == 'document' || targetCategory == 'document') {
      return DocumentConverters.convertDocumentFormat(
        filePath: filePath,
        outputPath: outputPath,
        targetExtension: cleanTarget,
        onProgress: onProgress,
      );
    }

    // IMAGE TO IMAGE
    if (sourceCategory == 'image' &&
        targetCategory == 'image' &&
        !['gif', 'tiff', 'tif'].contains(cleanFrom) &&
        !['gif', 'tiff', 'tif'].contains(cleanTarget)) {
      return ImageProcessingEngine.executeImageConversion(
        filePath: filePath,
        fromExtension: cleanFrom,
        targetExtension: cleanTarget,
        onProgress: onProgress,
      );
    }

    // VIDEO, AUDIO, ANIMATION AND SPECIAL IMAGE CONVERSIONS
    return executeVideoAUdioConversion(
      inputPath: filePath,
      outputPath: outputPath,
      targetExtension: cleanTarget,
      onProgress: onProgress,
    );
  }

  static Future<File> executeVideoAUdioConversion({
    required String inputPath,
    required String outputPath,
    required String targetExtension,
    void Function(double progress)? onProgress,
  }) async {
    final target = targetExtension.toLowerCase().replaceAll('.', '').trim();

    late final String command;

    // GIF
    if (target == 'gif') {
      command =
          '-y -i "$inputPath" -vf "fps=10,scale=160:-1" -an "$outputPath"';
    }
    // WEBM VIDEO
    else if (target == 'webm') {
      command =
          '-y -i "$inputPath" -c:v libvpx -pix_fmt yuv420p -c:a libvorbis "$outputPath"';
    }
    // STANDARD VIDEO CONTAINERS
    else if (['mp4', 'mov', 'avi', 'mkv'].contains(target)) {
      command =
          '-y -i "$inputPath" -c:v libx264 -pix_fmt yuv420p -c:a aac -b:a 128k "$outputPath"';
    }
    // AUDIO OUTPUTS
    else if (target == 'mp3') {
      command =
          '-y -i "$inputPath" -map 0:a:0 -vn -c:a libmp3lame -b:a 192k "$outputPath"';
    } else if (target == 'wav') {
      command =
          '-y -i "$inputPath" -map 0:a:0 -vn -c:a pcm_s16le "$outputPath"';
    } else if (target == 'm4a') {
      command =
          '-y -i "$inputPath" -map 0:a:0 -vn -c:a aac -b:a 192k "$outputPath"';
    } else if (target == 'flac') {
      command = '-y -i "$inputPath" -map 0:a:0 -vn -c:a flac "$outputPath"';
    } else if (target == 'ogg') {
      command =
          '-y -i "$inputPath" -map 0:a:0 -vn -c:a libvorbis -q:a 5 "$outputPath"';
    }
    // STATIC IMAGE EXTRACTION
    else if ([
      'png',
      'jpg',
      'jpeg',
      'bmp',
      'ico',
      'tiff',
      'tif',
    ].contains(target)) {
      command = '-y -i "$inputPath" -vframes 1 "$outputPath"';
    } else {
      throw Exception('Unsupported FFmpeg target: $target');
    }
    return VideoAudioConverters.convertVideoAudioFormat(
      inputPath: inputPath,
      outputPath: outputPath,
      command: command,
      requiresAudioStream: const {
        'mp3',
        'wav',
        'm4a',
        'flac',
        'ogg',
      }.contains(target),
      onProgress: onProgress,
    );
  }
}

// Assuming ImageConverters is imported here

class ImageProcessingEngine {
  // --- 1. The Main Thread Entry Point ---
  static Future<File> executeImageConversion({
    required String filePath,
    required String fromExtension,
    required String targetExtension,
    void Function(double progress)? onProgress,
  }) async {
    final sourceFile = File(filePath);
    final targetExtClean = targetExtension.toLowerCase();

    if (!await sourceFile.exists()) {
      throw Exception("Source file not found at: $filePath");
    }

    // 1. Read the input file bytes (Async I/O - perfectly safe for the main thread)
    onProgress?.call(0.1);
    final List<int> fileBytes = await sourceFile.readAsBytes();
    onProgress?.call(0.3);

    // 2. Offload the heavy CPU work to the isolate
    // We pack the raw bytes and the target extension into a map
    final isolateParams = {
      'bytes': fileBytes,
      'targetExtension': targetExtClean,
    };

    // The UI thread is totally free here!
    // compute() sends the bytes to the background and waits for the encoded result.
    final List<int> encodedBytes = await compute(
      _processImageInIsolate,
      isolateParams,
    );

    // Back on the main thread once the isolate is done
    onProgress?.call(0.8);

    // 3. Determine temp path (Path provider plugins often fail inside isolates, so do it here)
    final tempDir = await getTemporaryDirectory();
    final originalName = p.basenameWithoutExtension(filePath);
    final newPath = p.join(
      tempDir.path,
      "${originalName}_converted.$targetExtClean",
    );

    // 4. Write to file (Async I/O again)
    final outputFile = File(newPath);
    await outputFile.writeAsBytes(encodedBytes);

    onProgress?.call(1.0);
    return outputFile;
  }

  // --- 2. The Background Worker (Isolate) ---
  // This MUST remain static. It does pure data manipulation with zero UI/Plugin dependencies.
  static Future<List<int>> _processImageInIsolate(
    Map<String, dynamic> params,
  ) async {
    // Unpack parameters
    final List<int> bytes = params['bytes'] as List<int>;
    final String targetExt = params['targetExtension'] as String;

    final Uint8List uint8Bytes = Uint8List.fromList(bytes);

    // Decode the raw bytes into an in-memory Image object
    final img.Image? decodedImage = img.decodeImage(uint8Bytes);

    if (decodedImage == null) {
      throw Exception("Could not decode image format in isolate.");
    }

    // Run your custom conversion logic
    // NOTE: ImageConverters.convertImageFormat MUST only use pure Dart (no UI libraries)
    final encodedBytes = ImageConverters.convertImageFormat(
      decodedImage,
      targetExt,
    );

    // Return the final raw bytes back to the main thread
    return encodedBytes;
  }
}
