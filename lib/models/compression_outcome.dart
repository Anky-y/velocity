import 'dart:io';

import 'package:velocity/models/operation_failure.dart';

enum CompressionOutcomeStatus { compressed, noSavings, failed }

class CompressionOutcome {
  final CompressionOutcomeStatus status;

  // Compressed file, or the untouched original if there were no savings.
  // Null when compression failed.
  final File? outputFile;

  final int originalSizeBytes;
  final int? outputSizeBytes;

  final OperationFailure? failure;

  final String? message;

  const CompressionOutcome._({
    required this.status,
    this.outputFile,
    required this.originalSizeBytes,
    this.outputSizeBytes,
    this.failure,
    this.message,
  });

  factory CompressionOutcome.compressed({
    required File outputFile,
    required int originalSizeBytes,
    required int outputSizeBytes,
  }) {
    assert(outputSizeBytes < originalSizeBytes);

    return CompressionOutcome._(
      status: CompressionOutcomeStatus.compressed,
      outputFile: outputFile,
      originalSizeBytes: originalSizeBytes,
      outputSizeBytes: outputSizeBytes,
    );
  }

  factory CompressionOutcome.noSavings({
    required File originalFile,
    required int originalSizeBytes,
  }) {
    return CompressionOutcome._(
      status: CompressionOutcomeStatus.noSavings,
      outputFile: originalFile,
      originalSizeBytes: originalSizeBytes,
      outputSizeBytes: originalSizeBytes,
      message: 'No size reduction was achieved. The original file was kept.',
    );
  }

  factory CompressionOutcome.failed({
    required int originalSizeBytes,
    required OperationFailure failure,
  }) {
    return CompressionOutcome._(
      status: CompressionOutcomeStatus.failed,
      originalSizeBytes: originalSizeBytes,
      failure: failure,
      message: failure.message,
    );
  }

  int get bytesSaved {
    if (status != CompressionOutcomeStatus.compressed ||
        outputSizeBytes == null) {
      return 0;
    }

    final difference = originalSizeBytes - outputSizeBytes!;

    return difference > 0 ? difference : 0;
  }

  double get reductionPercent {
    if (originalSizeBytes <= 0) return 0;

    return (bytesSaved / originalSizeBytes) * 100;
  }

  bool get hasUsableOutput {
    return status == CompressionOutcomeStatus.compressed ||
        status == CompressionOutcomeStatus.noSavings;
  }
}
