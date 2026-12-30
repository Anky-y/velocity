import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/data/compression_format_registry.dart';
import 'package:velocity/data/conversion_format_registry.dart';
import 'image_compressors.dart';
import 'video_compressors.dart';
import 'audio_compressors.dart';
import 'document_compressors.dart';
import 'package:path_provider/path_provider.dart';

class CompressionManager {
  static Future<File> execute({
    required String filePath,
    required String extension,
    required void Function(double) onProgress,
    // Image UI Configuration States
    required double imageQuality,
    required String imageResize,
    required bool imagePreserveMetadata,
    // Video UI Configuration States
    required double videoQuality,
    required String videoResolution,
    required String videoFrameRate,
    required String videoAudioQuality,
    // Audio UI Configuration States
    required String audioBitrate,
    required String audioSampleRate,
    required String audioChannels,
    // Document UI Configuration States
    required double pdfImageQuality,
    required String pdfDownscaleDpi,
    required bool pdfRemoveMetadata,
  }) async {
    final cleanExt = extension.toLowerCase().replaceFirst('.', '').trim();

    final category = CompressionFormatRegistry.getCategory(cleanExt);

    if (category == null) {
      throw UnsupportedError(
        'Compression is not supported for .$cleanExt files.',
      );
    }

    // 1. Establish the target output cache path preserving the original extension identity
    final tempDir = await getTemporaryDirectory();
    final originalName = p.basenameWithoutExtension(filePath);
    final outputPath = p.join(
      tempDir.path,
      "${originalName}_compressed.$cleanExt",
    );

    debugPrint("--- Compression Master Core Pipeline ---");
    debugPrint("Source File Path: $filePath");
    debugPrint("Target Output Path: $outputPath");
    debugPrint("Identified Format Category: $category");

    // 2. Route Documents (PDF, docx, etc.)
    switch (category) {
      case 'Images':
        return ImageCompressors.compressImageFormat(
          filePath: filePath,
          outputPath: outputPath,
          extension: cleanExt,
          quality: imageQuality.toInt(),
          onProgress: onProgress,
          resizeStrategy: imageResize,
          preserveMetadata: imagePreserveMetadata,
        );

      case 'Videos':
        return VideoCompressors.compressVideo(
          inputPath: filePath,
          outputPath: outputPath,
          extension: cleanExt,
          crf: videoQuality.toInt(),
          resolution: videoResolution,
          frameRate: videoFrameRate,
          audioBitrate: videoAudioQuality,
          onProgress: onProgress,
        );

      case 'Audio':
        return AudioCompressors.compressAudio(
          inputPath: filePath,
          outputPath: outputPath,
          bitrate: audioBitrate,
          sampleRate: audioSampleRate,
          channels: audioChannels,
          onProgress: onProgress,
        );

      case 'Documents':
        return DocumentCompressors.compressDocumentFormat(
          filePath: filePath,
          outputPath: outputPath,
          extension: cleanExt,
          rasterQuality: pdfImageQuality.toInt(),
          downscaleDpi: pdfDownscaleDpi,
          stripMetadata: pdfRemoveMetadata,
          onProgress: onProgress,
        );

      default:
        throw UnsupportedError(
          'Compression is not supported for .$cleanExt files.',
        );
    }
  }
}
