import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/data/format_registry.dart';
import 'package:velocity/services/conversion/document_converters.dart';
import 'image_converters.dart';
import 'video_audio_converters.dart'; // 🚀 Added import for the new video converter worker
import 'dart:async';

class ConversionManager {
  static Future<File> execute({
    required String filePath,
    required String fromExtension,
    required String targetExtension,
    required String? fileType, // 'image', 'video', or 'audio'
    required void Function(double) onProgress,
  }) async {
    final cleanFrom = fromExtension.toLowerCase().trim();
    final cleanTarget = targetExtension.toLowerCase().trim();

    // 1. Fetch categorical mappings directly from your updated registry
    final sourceCategory =
        FormatRegistry.extensionToCategory[cleanFrom] ?? 'Image';
    final targetCategory =
        FormatRegistry.extensionToCategory[cleanTarget] ?? 'Image';

    // 2. Set up system temporary destination cache path
    final tempDir = Directory.systemTemp;
    final originalName = p.basenameWithoutExtension(filePath);
    final outputFileName = "$originalName.$cleanTarget";
    final outputPath = p.join(tempDir.path, outputFileName);

    print("Source Extension: $cleanFrom");
    print("Target Extension: $cleanTarget");
    print("Source Category: $sourceCategory");
    print("Target Category: $targetCategory");

    if (sourceCategory == 'document' || targetCategory == 'document') {
      return await DocumentConverters.convertDocumentFormat(
        filePath: filePath,
        outputPath: outputPath,
        targetExtension: cleanTarget,
        onProgress: onProgress,
      );
    }
    // 3. ELEGANT TRAFFIC ROUTING:
    else if (sourceCategory == 'image' &&
        targetCategory == 'image' &&
        cleanFrom != 'gif' &&
        cleanTarget != 'gif' &&
        cleanFrom != 'tiff' &&
        cleanTarget != 'tiff') {
      // 🖼️ Pass to your legacy image conversion processor module
      return ImageProcessingEngine.executeImageConversion(
        filePath: filePath,
        fromExtension: fromExtension,
        targetExtension: cleanTarget,
        onProgress: onProgress,
      );
    } else {
      // 🚀 FFmpeg handles everything else (Video➔Video, Video➔Audio, Video➔GIF, Audio➔Audio)
      return executeVideoAUdioConversion(
        inputPath: filePath,
        outputPath: outputPath,
        targetExtension: targetExtension,
        onProgress: onProgress,
      );
    }
  }


  static Future<File> executeVideoAUdioConversion({
    required String inputPath,
    required String outputPath,
    required String targetExtension, // 🚀 ADD THIS PARAMETER
    void Function(double progress)? onProgress,
  }) async {
    final cleanTarget = targetExtension
        .toLowerCase()
        .replaceAll('.', '')
        .trim();
    // Build the core FFmpeg instruction payload
    String command;
    if (cleanTarget == 'gif') {
      command =
          '-y -i "$inputPath" -vf "fps=10,scale=160:-1" -an "$outputPath"';
    } else if (cleanTarget == 'webm') {
      // Universal WebM target delivery
      command =
          '-y -i "$inputPath" -c:v libvpx -pix_fmt yuv420p -c:a libvorbis "$outputPath"';
    } else if (['mp4', 'mov', 'avi', 'mkv'].contains(cleanTarget)) {
      // Standard universal container codecs
      command =
          '-y -i "$inputPath" -c:v libx264 -pix_fmt yuv420p -c:a aac -b:a 128k "$outputPath"';
    } else if ([
      'png',
      'jpg',
      'jpeg',
      'bmp',
      'ico',
      'tiff',
    ].contains(cleanTarget)) {
      // 🖼️ EXTRACT FIRST FRAME FROM ANIMATION TO STATIC IMAGE
      command = '-y -i "$inputPath" -vframes 1 "$outputPath" -y';
    } else {
      // Pure audio outputs (mp3, wav, m4a, flac, ogg)
      command = '-y -i "$inputPath" -vn "$outputPath"';
    }

    return VideoAudioConverters.convertVideoAudioFormat(
      inputPath: inputPath,
      outputPath: outputPath,
      command: command,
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
    final List<int> encodedBytes = await compute(_processImageInIsolate, isolateParams);
    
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
  static Future<List<int>> _processImageInIsolate(Map<String, dynamic> params) async {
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