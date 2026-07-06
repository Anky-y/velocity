import 'dart:typed_data';

class PdfPageModel {
  final String? sourcePdfPath;

  final int originalIndex;

  final Uint8List thumbnail;

  bool isSelected;

  bool isDeleted;

  int rotationDegrees;

  PdfPageModel({
    this.sourcePdfPath,
    required this.originalIndex,
    required this.thumbnail,
    this.isSelected = false,
    this.isDeleted = false,
    this.rotationDegrees = 0,
  });

  /// Helper to check if a rotation mutation is applied
  int get syncfusionRotationValue {
    switch (rotationDegrees % 360) {
      case 90:
        return 90; // Syncfusion uses 90, 180, 270 degrees
      case 180:
        return 180;
      case 270:
        return 270;
      default:
        return 0;
    }
  }
}
