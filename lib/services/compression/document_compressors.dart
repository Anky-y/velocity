import 'dart:io';

class DocumentCompressors {
  static Future<File> compressDocumentFormat({
    required String filePath,
    required String outputPath,
    required int rasterQuality,
    required String downscaleDpi,
    required bool stripMetadata,
    required void Function(double) onProgress,
  }) async {
    onProgress(0.2);
    // TODO: Connect this to your platform print/PDF down-sampler engine
    final originalFile = File(filePath);
    final output = await originalFile.copy(outputPath);
    onProgress(1.0);
    return output;
  }
}
