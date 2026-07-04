import 'dart:io';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:velocity/models/pdfPageModel.dart';

class PdfProcessingEngine {
  
  /// Processes the modifications and outputs up to two files:
  /// 1. The modified main PDF file.
  /// 2. An extracted PDF file (if any pages were flagged for extraction).
  static Future<Map<String, File>> applyChanges({
    required String originalPdfPath,
    required List<PdfPageModel> modifiedPages,
    required String outputDirectoryPath,
  }) async {
    
    // 1. Read the original source document bytes
    final List<int> originalBytes = await File(originalPdfPath).readAsBytes();
    
    // Create separate structural documents for output
    final PdfDocument mainOutputDoc = PdfDocument();
    final PdfDocument extractionOutputDoc = PdfDocument();

    bool hasExtractedPages = false;

    // 2. Iterate through the pages in their NEW user-defined order
    for (var pageModel in modifiedPages) {
      
      // If marked for extraction, copy it over to the extraction document
      if (pageModel.isSelectedForExtraction) {
        hasExtractedPages = true;
        _importAndMutatePage(
          sourceBytes: originalBytes,
          sourceIndex: pageModel.originalIndex,
          destinationDoc: extractionOutputDoc,
          rotation: pageModel.syncfusionRotationValue,
        );
      }

      // If it's deleted, skip adding it to the main output document
      if (pageModel.isDeleted) {
        continue;
      }

      // Otherwise, add it to the main rearranged document
      _importAndMutatePage(
        sourceBytes: originalBytes,
        sourceIndex: pageModel.originalIndex,
        destinationDoc: mainOutputDoc,
        rotation: pageModel.syncfusionRotationValue,
      );
    }

    // 3. Save files out to disk
    Map<String, File> outputFiles = {};

    if (mainOutputDoc.pages.count > 0) {
      final File mainFile = File('$outputDirectoryPath/reordered_document.pdf');
      await mainFile.writeAsBytes(await mainOutputDoc.save());
      outputFiles['main'] = mainFile;
    }
    mainOutputDoc.dispose();

    if (hasExtractedPages) {
      final File extractedFile = File('$outputDirectoryPath/extracted_pages.pdf');
      await extractedFile.writeAsBytes(await extractionOutputDoc.save());
      outputFiles['extracted'] = extractedFile;
    }
    extractionOutputDoc.dispose();

    return outputFiles;
  }

  /// Internal helper to pull a clean page structure from source bytes,
  /// apply rotation transformations, and append it onto a destination document.
  static void _importAndMutatePage({
    required List<int> sourceBytes,
    required int sourceIndex,
    required PdfDocument destinationDoc,
    required int rotation,
  }) {
    // Open a temporary instance of the document to extract the individual page structural data
    final PdfDocument tempSource = PdfDocument(inputBytes: sourceBytes);
    
    // Append the specific page into our new layout document template
    final PdfPage importedPage = destinationDoc.pages.addPage(tempSource, sourceIndex);
    
    // Apply rotation modifications structurally if the user altered orientation
    if (rotation != 0) {
      switch (rotation) {
        case 90:
          importedPage.rotation = PdfPageRotation.rotateAngle90;
          break;
        case 180:
          importedPage.rotation = PdfPageRotation.rotateAngle180;
          break;
        case 270:
          importedPage.rotation = PdfPageRotation.rotateAngle270;
          break;
      }
    }
    
    tempSource.dispose();
  }
}