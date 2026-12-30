import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:velocity/data/compression_format_registry.dart';
import 'package:velocity/models/compression_outcome.dart';
import 'package:velocity/models/operation_failure.dart';

import 'image_compressors.dart';
import 'video_compressors.dart';
import 'audio_compressors.dart';
import 'document_compressors.dart';

import 'package:velocity/models/operation_cancellation.dart';

class CompressionManager {
  static Future<CompressionOutcome> execute({
    required String filePath,
    required String extension,
    required void Function(double) onProgress,
    OperationCancellationToken? cancellationToken,
    // Image settings
    required double imageQuality,
    required String imageResize,
    required bool imagePreserveMetadata,

    // Video settings
    required double videoQuality,
    required String videoResolution,

    // Audio settings
    required String audioBitrate,
    required String audioSampleRate,
    required String audioChannels,
    required String audioFlacCompressionLevel,
    required String audioWavEncoding,
  }) async {
    File? sourceFile;
    File? generatedOutput;
    Directory? workspace;

    int sourceSizeBytes = 0;

    try {
      cancellationToken?.throwIfCancelled();
      final cleanExt = extension.toLowerCase().replaceFirst('.', '').trim();

      final category = CompressionFormatRegistry.getCategory(cleanExt);

      // --------------------------------------------------
      // 1. VALIDATE FORMAT
      // --------------------------------------------------

      if (category == null) {
        return CompressionOutcome.failed(
          originalSizeBytes: 0,
          failure: OperationFailure(
            category: OperationFailureCategory.compatibility,
            code: 'unsupported_format',
            message: 'Compression is not supported for .$cleanExt files.',
            technicalDetails:
                'No compression registry category was found for .$cleanExt.',
          ),
        );
      }

      // --------------------------------------------------
      // 2. VALIDATE SOURCE
      // --------------------------------------------------

      final source = File(filePath);
      sourceFile = source;

      if (!await source.exists()) {
        return CompressionOutcome.failed(
          originalSizeBytes: 0,
          failure: const OperationFailure(
            category: OperationFailureCategory.source,
            code: 'source_missing',
            message: "Couldn't find the original file.",
          ),
        );
      }

      sourceSizeBytes = await source.length();

      if (sourceSizeBytes <= 0) {
        return CompressionOutcome.failed(
          originalSizeBytes: sourceSizeBytes,
          failure: const OperationFailure(
            category: OperationFailureCategory.source,
            code: 'source_empty',
            message: 'This file is empty and cannot be compressed.',
          ),
        );
      }

      onProgress(0.05);

      cancellationToken?.throwIfCancelled();

      // --------------------------------------------------
      // 3. CREATE UNIQUE WORKSPACE
      // --------------------------------------------------

      final tempRoot = await getTemporaryDirectory();

      workspace = await tempRoot.createTemp('velocity_compression_');

      final originalName = p.basenameWithoutExtension(filePath);

      final safeName = originalName.isEmpty ? 'compressed' : originalName;

      final outputPath = p.join(
        workspace.path,
        '${safeName}_compressed.$cleanExt',
      );

      debugPrint('--- Velocity Compression Pipeline ---');
      debugPrint('Source: $filePath');
      debugPrint('Output: $outputPath');
      debugPrint('Category: $category');
      debugPrint('Original size: $sourceSizeBytes bytes');

      // --------------------------------------------------
      // 4. ROUTE TO FORMAT-SPECIFIC COMPRESSOR
      // --------------------------------------------------
      cancellationToken?.throwIfCancelled();

      late final File compressedFile;

      switch (category) {
        case 'Images':
          compressedFile = await ImageCompressors.compressImageFormat(
            filePath: filePath,
            outputPath: outputPath,
            extension: cleanExt,
            quality: imageQuality.toInt(),
            resizeStrategy: imageResize,
            preserveMetadata: imagePreserveMetadata,
            onProgress: onProgress,
          );
          break;

        case 'Videos':
          compressedFile = await VideoCompressors.compressVideo(
            inputPath: filePath,
            outputPath: outputPath,
            extension: cleanExt,
            crf: videoQuality.toInt(),
            resolution: videoResolution,
            onProgress: onProgress,
            cancellationToken: cancellationToken,
          );
          break;

        case 'Audio':
          compressedFile = await AudioCompressors.compressAudio(
            inputPath: filePath,
            outputPath: outputPath,
            extension: cleanExt,
            bitrate: audioBitrate,
            sampleRate: audioSampleRate,
            channels: audioChannels,
            flacCompressionLevel: audioFlacCompressionLevel,
            wavEncoding: audioWavEncoding,
            onProgress: onProgress,
            cancellationToken: cancellationToken,
          );
          break;

        case 'Documents':
          compressedFile = await DocumentCompressors.compressDocumentFormat(
            filePath: filePath,
            outputPath: outputPath,
            onProgress: onProgress,
          );
          break;

        default:
          throw OperationFailureException(
            OperationFailure(
              category: OperationFailureCategory.compatibility,
              code: 'unsupported_category',
              message: 'This file category is not supported.',
              technicalDetails: 'Category: $category',
            ),
          );
      }

      cancellationToken?.throwIfCancelled();

      generatedOutput = compressedFile;

      // --------------------------------------------------
      // 5. VALIDATE BASIC OUTPUT
      // --------------------------------------------------

      if (_samePath(compressedFile, source)) {
        throw OperationFailureException(
          const OperationFailure(
            category: OperationFailureCategory.output,
            code: 'source_overwrite_prevented',
            message: 'The compressor returned the original file.',
            technicalDetails:
                'An output must never overwrite or alias the source file.',
          ),
        );
      }

      if (!await compressedFile.exists()) {
        throw OperationFailureException(
          const OperationFailure(
            category: OperationFailureCategory.output,
            code: 'output_missing',
            message: 'The compressor did not produce an output file.',
          ),
        );
      }

      final outputSizeBytes = await compressedFile.length();

      if (outputSizeBytes <= 0) {
        throw OperationFailureException(
          const OperationFailure(
            category: OperationFailureCategory.output,
            code: 'output_empty',
            message: 'The compressor produced an empty file.',
          ),
        );
      }

      debugPrint('Output size: $outputSizeBytes bytes');

      // --------------------------------------------------
      // 6. COMPARE ORIGINAL AND OUTPUT SIZES
      // --------------------------------------------------

      if (outputSizeBytes >= sourceSizeBytes) {
        debugPrint('No savings. Keeping original file instead.');

        // Delete the larger/equal temporary output.
        await _deleteGeneratedOutput(compressedFile, source);

        // Remove the now-unused workspace.
        await _deleteWorkspace(workspace);

        workspace = null;
        generatedOutput = null;

        return CompressionOutcome.noSavings(
          originalFile: source,
          originalSizeBytes: sourceSizeBytes,
        );
      }

      // --------------------------------------------------
      // 7. RETURN A REAL COMPRESSION RESULT
      // --------------------------------------------------

      final outcome = CompressionOutcome.compressed(
        outputFile: compressedFile,
        originalSizeBytes: sourceSizeBytes,
        outputSizeBytes: outputSizeBytes,
      );

      debugPrint('Compression successful.');
      debugPrint('Bytes saved: ${outcome.bytesSaved}');
      debugPrint('Reduction: ${outcome.reductionPercent.toStringAsFixed(2)}%');

      // Do not delete the workspace here.
      // Its compressed output is needed by the results screen.

      onProgress(1.0);

      return outcome;
    } catch (error, stackTrace) {
      debugPrint('Compression failed: $error');
      debugPrint('$stackTrace');

      await _deleteGeneratedOutput(generatedOutput, sourceFile);
      await _deleteWorkspace(workspace);

      if (error is OperationCancelledException) {
        rethrow;
      }

      if (cancellationToken?.isCancelled ?? false) {
        throw const OperationCancelledException();
      }

      final failure = error is OperationFailureException
          ? error.failure
          : OperationFailure.fromException(error);

      return CompressionOutcome.failed(
        originalSizeBytes: sourceSizeBytes,
        failure: failure,
      );
    }
  }

  // --------------------------------------------------
  // HELPERS
  // --------------------------------------------------

  static bool _samePath(File first, File second) {
    final firstPath = p.normalize(first.absolute.path);
    final secondPath = p.normalize(second.absolute.path);

    return firstPath == secondPath;
  }

  static Future<void> _deleteGeneratedOutput(File? output, File? source) async {
    if (output == null) return;

    // Never accidentally delete the original.
    if (source != null && _samePath(output, source)) {
      return;
    }

    try {
      if (await output.exists()) {
        await output.delete();
      }
    } catch (error) {
      debugPrint('Temporary output cleanup failed: $error');
    }
  }

  static Future<void> _deleteWorkspace(Directory? workspace) async {
    if (workspace == null) return;

    try {
      if (await workspace.exists()) {
        await workspace.delete(recursive: true);
      }
    } catch (error) {
      debugPrint('Compression workspace cleanup failed: $error');
    }
  }
}
