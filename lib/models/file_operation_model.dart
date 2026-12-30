import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:velocity/data/conversion_format_registry.dart';
import 'package:velocity/models/compression_outcome.dart';
import 'package:velocity/models/operation_failure.dart';

class OperationType {
  final String name;
  final String description;
  final IconData icon;

  const OperationType({
    required this.name,
    required this.description,
    required this.icon,
  });
}

enum ConversionStatus { pending, processing, done, failed }

class FileOperationItem {
  final String id;

  PlatformFile file;

  final String originalExtension;

  String? selectedTargetExtension;

  final int? originalSize;

  bool isCompression;

  ConversionStatus status;

  double progress;

  OperationFailure? failure;

  // Compression-specific result information.
  // Remains null for ordinary conversions.
  CompressionOutcome? compressionOutcome;

  FileOperationItem({
    required this.id,
    required this.file,
    required this.originalExtension,
    this.selectedTargetExtension,
    this.isCompression = false,
    this.status = ConversionStatus.pending,
    this.progress = 0.0,
    this.originalSize,
    this.failure,
    this.compressionOutcome,
  });

  bool get isReady => isCompression || selectedTargetExtension != null;

  List<String> get availableTargetExtensions {
    if (isCompression) return [originalExtension];

    return FormatRegistry.conversionRules[originalExtension] ?? [];
  }

  bool supportsFormat(String format) {
    return availableTargetExtensions.contains(format);
  }

  FileOperationItem copyWith({
    String? id,
    PlatformFile? file,
    String? originalExtension,
    String? selectedTargetExtension,
    bool? isCompression,
    ConversionStatus? status,
    double? progress,
    OperationFailure? failure,
    CompressionOutcome? compressionOutcome,
    bool clearFailure = false,
    bool clearCompressionOutcome = false,
  }) {
    return FileOperationItem(
      id: id ?? this.id,
      file: file ?? this.file,
      originalExtension: originalExtension ?? this.originalExtension,
      selectedTargetExtension:
          selectedTargetExtension ?? this.selectedTargetExtension,
      isCompression: isCompression ?? this.isCompression,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      failure: clearFailure ? null : failure ?? this.failure,
      compressionOutcome: clearCompressionOutcome
          ? null
          : compressionOutcome ?? this.compressionOutcome,
      originalSize: originalSize,
    );
  }
}
