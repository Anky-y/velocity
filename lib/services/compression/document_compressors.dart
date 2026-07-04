import 'dart:io';
import 'package:simple_pdf_compression/simple_pdf_compression.dart';

class DocumentCompressors {
  static Future<File> compressDocumentFormat({
    required String filePath,
    required String outputPath,
    required String extension,
    required int rasterQuality,      // 0 - 100 from UI slider
    required String downscaleDpi,    // e.g., "150 DPI" from UI
    required bool stripMetadata,     // true / false from UI
    required void Function(double) onProgress,
  }) async {
    final cleanExt = extension.toLowerCase().replaceAll('.', '').trim();
    onProgress(0.2);
    final compressorEngine = PDFCompression();
    if (cleanExt == 'pdf') {
      final inputPdfFile = File(filePath);

      // 🚀 The quality setting controls the size reduction algorithm (0 = max compression, 100 = highest quality)
      final File compressedResult = await compressorEngine.compressPdf(
        inputPdfFile,
        quality: rasterQuality, 
      );

      // if (compressedResult == null) {
      //   throw Exception("PDF compression engine failed to optimize document.");
      // }

      // Move the resulting file over to our standardized central outputPath
      await compressedResult.copy(outputPath);
    } else {
      // Non-PDF structural documents fallback
      final sourceFile = File(filePath);
      await sourceFile.copy(outputPath);
    }

    onProgress(1.0);
    return File(outputPath);
  }
}