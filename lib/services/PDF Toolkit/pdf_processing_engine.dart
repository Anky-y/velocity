import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:velocity/models/pdf_page_model.dart';

class PdfProcessingEngine {
  
  // --- 1. The Main Thread Entry Point ---
  static Future<Map<String, File>> applyChanges({
    required String originalPdfPath,
    required List<PdfPageModel> modifiedPages,
    required String outputDirectoryPath,
  }) async {
    
    // Package all required parameters into a Map to send across the isolate boundary
    final params = {
      'originalPdfPath': originalPdfPath,
      'modifiedPages': modifiedPages,
      'outputDirectoryPath': outputDirectoryPath,
    };

    // Offload the heavy work to a background thread
    // This entirely frees up the main thread so animations stay perfectly smooth at 60/120fps.
    final Map<String, String> generatedFilePaths = await compute(_processPdfInIsolate, params);

    // Reconstruct the File objects on the main thread from the returned paths
    return generatedFilePaths.map((key, path) => MapEntry(key, File(path)));
  }

  // --- 2. The Background Worker (Isolate) ---
  // This MUST remain a static method. It cannot access UI components.
  static Future<Map<String, String>> _processPdfInIsolate(Map<String, dynamic> params) async {
    // Unpack parameters
    final String originalPdfPath = params['originalPdfPath'] as String;
    final List<PdfPageModel> modifiedPages = params['modifiedPages'] as List<PdfPageModel>;
    final String outputDirectoryPath = params['outputDirectoryPath'] as String;

    final List<int> originalBytes = await File(originalPdfPath).readAsBytes();

    final PdfDocument sourceDoc = PdfDocument(inputBytes: originalBytes);
    final PdfDocument mainOutputDoc = PdfDocument();
    final PdfDocument extractionOutputDoc = PdfDocument();

    bool hasExtractedPages = false;

    for (final pageModel in modifiedPages) {
      // Identifies synthetic blank pages safely
      final bool isBlankPage = pageModel.originalIndex >= sourceDoc.pages.count;
      print("FILE::::::::::: ${pageModel.rotationDegrees}");

      // Extraction branch
      if (pageModel.isSelectedForExtraction) {
        hasExtractedPages = true;

        _importAndMutatePage(
          sourceDoc: sourceDoc,
          sourceIndex: pageModel.originalIndex,
          destinationDoc: extractionOutputDoc,
          rotation: pageModel.rotationDegrees,
          isBlank: isBlankPage,
        );
      }

      // Delete branch
      if (pageModel.isDeleted) {
        continue;
      }

      // Main output branch
      _importAndMutatePage(
        sourceDoc: sourceDoc,
        sourceIndex: pageModel.originalIndex,
        destinationDoc: mainOutputDoc,
        rotation: pageModel.rotationDegrees,
        isBlank: isBlankPage,
      );
    }

    // We store Strings (paths) instead of Files because Strings are universally 
    // safe to pass back across isolate boundaries without memory mapping issues.
    final Map<String, String> outputPaths = {};

    if (mainOutputDoc.pages.count > 0) {
      final path = '$outputDirectoryPath/reordered_document.pdf';
      final file = File(path);
      await file.writeAsBytes(await mainOutputDoc.save());
      outputPaths['main'] = path;
    }
    mainOutputDoc.dispose();

    if (hasExtractedPages) {
      final path = '$outputDirectoryPath/extracted_pages.pdf';
      final file = File(path);
      await file.writeAsBytes(await extractionOutputDoc.save());
      outputPaths['extracted'] = path;
    }
    extractionOutputDoc.dispose();

    sourceDoc.dispose();

    return outputPaths;
  }

  // --- 3. Helper Method (Runs inside the isolate) ---
  static void _importAndMutatePage({
    required PdfDocument sourceDoc,
    required int sourceIndex,
    required PdfDocument destinationDoc,
    required int rotation,
    required bool isBlank,
  }) {
    Size targetSize;

    if (isBlank) {
      targetSize = sourceDoc.pages.count > 0
          ? sourceDoc.pages[0].size
          : const Size(595, 842);
    } else {
      targetSize = sourceDoc.pages[sourceIndex].size;
    }

    // 1. Isolate document settings per page using layout sections
    final PdfSection section = destinationDoc.sections!.add();
    section.pageSettings.size = targetSize;

    // FIX 1: Hard reset every single margin edge to 0 to prevent default padding injection
    section.pageSettings.margins.left = 0;
    section.pageSettings.margins.top = 0;
    section.pageSettings.margins.right = 0;
    section.pageSettings.margins.bottom = 0;

    // FIX 2: Set rotation flag directly onto the section level container
    if (rotation != 0) {
      section.pageSettings.rotate = _mapRotation(rotation);
    }

    // 2. Spawn the page inside our cleanly isolated section context
    final PdfPage destinationPage = section.pages.add();

    // FIX 3: Also set the rotation flag onto the specific page node for universal viewer support
    if (rotation != 0) {
      destinationPage.rotation = _mapRotation(rotation);
    }

    // 3. Paint layout contents matching client canvas bounds 1:1
    if (!isBlank) {
      final PdfPage sourcePage = sourceDoc.pages[sourceIndex];
      final PdfTemplate template = sourcePage.createTemplate();

      destinationPage.graphics.drawPdfTemplate(
        template,
        Offset.zero,
        destinationPage.getClientSize(), // FIX 4: Draws perfectly to zero-padded canvas edges
      );
    }
  }

  static PdfPageRotateAngle _mapRotation(int rotation) {
    switch (rotation) {
      case 1:
        return PdfPageRotateAngle.rotateAngle90;
      case 2:
        return PdfPageRotateAngle.rotateAngle180;
      case 3:
        return PdfPageRotateAngle.rotateAngle270;
      default:
        return PdfPageRotateAngle.rotateAngle0;
    }
  }
}