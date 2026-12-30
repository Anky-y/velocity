import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:velocity/data/conversion_format_registry.dart';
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
  PlatformFile file; // The actual file picked
  final String originalExtension; // e.g., 'png'
  String? selectedTargetExtension; // e.g., 'pdf' (null if compressing)
  final int? originalSize;
  // 🚀 New: Explicitly track if this item is in a compression pipeline
  bool isCompression;
  ConversionStatus status;
  double progress;
  OperationFailure? failure;

  FileOperationItem({
    required this.id,
    required this.file,
    required this.originalExtension,
    this.selectedTargetExtension,
    this.isCompression =
        false, // Defaults to false so your old conversion views don't break!
    this.status = ConversionStatus.pending,
    this.progress = 0.0,
    
    this.originalSize,
    this.failure
  });

  // 🚀 FIX: A file is ready if it's a compression task, OR if a conversion target is selected!
  bool get isReady => isCompression || selectedTargetExtension != null;

  // Dynamically lookup what this specific file can be converted into
  List<String> get availableTargetExtensions {
    if (isCompression) return [originalExtension]; // Compression targets itself
    return FormatRegistry.conversionRules[originalExtension] ?? [];
  }

  // Helper to check if a universal format is supported by this file
  bool supportsFormat(String format) {
    return availableTargetExtensions.contains(format);
  }

  FileOperationItem copyWith({
    String? id,
    PlatformFile? file,
    String? originalExtension,
    String? selectedTargetExtension,
    bool? isCompression, // Added to copyWith matrix
    ConversionStatus? status,
    double? progress,
    OperationFailure? failure,
    bool clearFailure = false,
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
      originalSize: originalSize,
    );
  }
}
