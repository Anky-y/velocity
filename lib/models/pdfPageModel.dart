import 'dart:typed_data';

class PdfPageModel {
  /// The permanent index of the page in the original document (0-indexed).
  final int originalIndex;

  /// The original page number display (1-indexed, e.g., "Page 1").
  final int initialPageNumber;

  /// The preview thumbnail image bytes extracted from the page.
  final Uint8List imageBytes;

  /// Tracks the current visual position in the grid (updates on reorder).
  int currentPageNumber;

  /// Flag to mark if the page should be omitted from the main document output.
  bool isDeleted;

  /// Flag to mark if this specific page should be branched into a brand new PDF.
  bool isSelectedForExtraction;

  /// The rotation angle of the page. 
  /// Must be increments of 90 degrees (e.g., 0, 90, 180, 270).
  int rotationAngle;

  PdfPageModel({
    required this.originalIndex,
    required this.initialPageNumber,
    required this.imageBytes,
    required this.currentPageNumber,
    this.isDeleted = false,
    this.isSelectedForExtraction = false,
    this.rotationAngle = 0,
  });

  /// Helper to check if a rotation mutation is applied
  int get syncfusionRotationValue {
    switch (rotationAngle % 360) {
      case 90: return 90; // Syncfusion uses 90, 180, 270 degrees
      case 180: return 180;
      case 270: return 270;
      default: return 0;
    }
  }
}