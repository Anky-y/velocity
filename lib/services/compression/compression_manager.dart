import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/data/format_registry.dart';
import 'image_compressors.dart';
import 'videoAudio_compressors.dart';
import 'document_compressors.dart';

class CompressionManager {
  static Future<File> execute({
    required String filePath,
    required String extension,
    required void Function(double) onProgress,
    // Image UI States
    required double imageQuality,
    required String imageResize,
    required bool imagePreserveMetadata,
    // Video UI States
    required double videoQuality,
    required String videoResolution,
    required String videoFrameRate,
    required String videoAudioQuality,
    // Audio UI States
    required String audioBitrate,
    required String audioSampleRate,
    required String audioChannels,
    // PDF UI States
    required double pdfImageQuality,
    required String pdfDownscaleDpi,
    required bool pdfRemoveMetadata,
  }) async {
    final cleanExt = extension.toLowerCase().trim();
    final category = FormatRegistry.extensionToCategory[cleanExt] ?? 'image';

    // Set up standard system destination path matching your convention
    final tempDir = Directory.systemTemp;
    final originalName = p.basenameWithoutExtension(filePath);
    final outputFileName = "${originalName}_compressed.$cleanExt";
    final outputPath = p.join(tempDir.path, outputFileName);

    print("Compression Target File: $filePath");
    print("Detected File Category: $category");

    // 1. ROUTE DOCUMENTS / PDFS
    if (category == 'document') {
      return await DocumentCompressors.compressDocumentFormat(
        filePath: filePath,
        outputPath: outputPath,
        rasterQuality: pdfImageQuality.toInt(),
        downscaleDpi: pdfDownscaleDpi,
        stripMetadata: pdfRemoveMetadata,
        onProgress: onProgress,
      );
    }
    // 2. ROUTE NATIVE IMAGES (Excluding animated types requiring FFmpeg)
    else if (category == 'image' && cleanExt != 'gif' && cleanExt != 'tiff') {
      return await executeImageCompression(
        filePath: filePath,
        outputPath: outputPath,
        quality: imageQuality.toInt(),
        resizeStrategy: imageResize,
        onProgress: onProgress,
      );
    }
    // 3. ROUTE FFMPEG HEAVY LIFTERS (Video, Audio, and animated image sequences)
    else {
      return await executeVideoAudioCompression(
        inputPath: filePath,
        outputPath: outputPath,
        category: category,
        crf: videoQuality.toInt(),
        resolution: videoResolution,
        fps: videoFrameRate,
        vAudioQuality: videoAudioQuality,
        aBitrate: audioBitrate,
        aSampleRate: audioSampleRate,
        aChannels: audioChannels,
        onProgress: onProgress,
      );
    }
  }

  // --- IMAGE PROCESSING INTERMEDIARY LAYER ---
  static Future<File> executeImageCompression({
    required String filePath,
    required String outputPath,
    required int quality,
    required String resizeStrategy,
    required void Function(double progress) onProgress,
  }) async {
    final sourceFile = File(filePath);
    if (!await sourceFile.exists()) {
      throw Exception("Source file not found at: $filePath");
    }

    onProgress(0.1);
    final List<int> fileBytes = await sourceFile.readAsBytes();
    onProgress(0.3);

    final Uint8List uint8Bytes = Uint8List.fromList(fileBytes);
    final img.Image? decodedImage = img.decodeImage(uint8Bytes);
    if (decodedImage == null) {
      throw Exception("Could not decode image processing pipeline.");
    }
    onProgress(0.5);

    // Hand off manipulation work to your dedicated image compressor worker
    final compressedBytes = ImageCompressors.compressImageFormat(
      decodedImage,
      quality: quality,
      resizeStrategy: resizeStrategy,
    );
    onProgress(0.8);

    final outputFile = File(outputPath);
    await outputFile.writeAsBytes(compressedBytes);

    onProgress(1.0);
    return outputFile;
  }

  // --- FFmpeg COMMAND-BUILDING INTERMEDIARY LAYER ---
  static Future<File> executeVideoAudioCompression({
    required String inputPath,
    required String outputPath,
    required String category,
    required int crf,
    required String resolution,
    required String fps,
    required String vAudioQuality,
    required String aBitrate,
    required String aSampleRate,
    required String aChannels,
    required void Function(double progress) onProgress,
  }) async {
    // Programmatically construct parameters based on current UI state selections
    String videoFilters = "";
    String audioFilters = "";

    // Map resolutions down to FFmpeg sizing strings
    if (resolution == '1080p') videoFilters += "scale=-2:1080";
    if (resolution == '720p') videoFilters += "scale=-2:720";
    if (resolution == '480p') videoFilters += "scale=-2:480";

    if (fps != 'Keep Original') {
      final numericalFps = fps.replaceAll(' FPS', '');
      videoFilters += videoFilters.isEmpty
          ? "fps=$numericalFps"
          : ",fps=$numericalFps";
    }

    final vfFlag = videoFilters.isEmpty ? "" : '-vf "$videoFilters"';

    String command;
    if (category == 'video') {
      final audioBitExpress = vAudioQuality == 'Keep'
          ? '-c:a copy'
          : '-c:a aac -b:a ${vAudioQuality.replaceAll(' kbps', 'k')}';
      command =
          '-y -i "$inputPath" -c:v libx264 -crf $crf $vfFlag $audioBitExpress "$outputPath"';
    } else {
      // Audio Compression Flag Generation
      final chCount = aChannels == 'Mono' ? '1' : '2';
      final parsedBitrate = aBitrate.replaceAll(' kbps', 'k');
      final srFlag = aSampleRate == 'Keep'
          ? ""
          : '-ar ${aSampleRate.replaceAll('kHz', '000')}';

      command =
          '-y -i "$inputPath" -vn -c:a aac -b:a $parsedBitrate -ac $chCount $srFlag "$outputPath"';
    }

    // Delegate the native operation directly to the videoAudio compressor core
    return VideoAudioCompressors.compressVideoAudioFormat(
      outputPath: outputPath,
      command: command,
      onProgress: onProgress,
    );
  }
}
