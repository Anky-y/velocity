import 'dart:typed_data';

class PdfPageModel {
  final String? sourcePdfPath;
  final int originalIndex;
  final Uint8List thumbnail;

  bool isSelectedForExtraction;
  bool isDeleted;

  int rotationDegrees;

  PdfPageModel({
    this.sourcePdfPath,
    required this.originalIndex,
    required this.thumbnail,
    this.isSelectedForExtraction = false,
    this.isDeleted = false,
    this.rotationDegrees = 0,
  });

  int get syncfusionRotationValue => rotationDegrees;
}
