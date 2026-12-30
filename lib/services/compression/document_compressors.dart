import 'dart:io';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'package:velocity/models/operation_failure.dart';

class _PdfSnapshot {
  final int pageCount;
  final int formFieldCount;
  final int bookmarkCount;
  final int attachmentCount;
  final int annotationCount;
  final List<String> pageTexts;
  final bool hasSignatureFields;

  const _PdfSnapshot({
    required this.pageCount,
    required this.formFieldCount,
    required this.bookmarkCount,
    required this.attachmentCount,
    required this.annotationCount,
    required this.pageTexts,
    required this.hasSignatureFields,
  });
}

class DocumentCompressors {
  static Future<File> compressDocumentFormat({
    required String filePath,
    required String outputPath,
    required void Function(double) onProgress,
  }) async {
    final inputFile = File(filePath);

    if (!await inputFile.exists()) {
      _fail(
        OperationFailureCategory.source,
        'pdf_source_missing',
        "Couldn't find the original PDF.",
      );
    }

    if (await inputFile.length() <= 0) {
      _fail(
        OperationFailureCategory.source,
        'pdf_source_empty',
        'The PDF file is empty.',
      );
    }

    PdfDocument? sourceDocument;
    PdfDocument? outputDocument;

    try {
      onProgress(0.10);

      // --------------------------------------------------
      // 1. LOAD ORIGINAL PDF
      // --------------------------------------------------

      final inputBytes = await inputFile.readAsBytes();

      sourceDocument = PdfDocument(inputBytes: inputBytes);

      onProgress(0.25);

      // --------------------------------------------------
      // 2. INSPECT ORIGINAL DOCUMENT
      // --------------------------------------------------

      final sourceSnapshot = _createSnapshot(sourceDocument);

      if (sourceSnapshot.pageCount <= 0) {
        _fail(
          OperationFailureCategory.requirements,
          'pdf_no_pages',
          'This PDF does not contain any readable pages.',
        );
      }

      // Rewriting a signed PDF invalidates its existing signatures.
      // Refuse rather than silently destroy signature validity.
      if (sourceSnapshot.hasSignatureFields) {
        _fail(
          OperationFailureCategory.compatibility,
          'pdf_digital_signature_present',
          'This PDF contains a digital signature field and cannot be '
              'safely compressed without affecting signature validity.',
        );
      }

      onProgress(0.40);

      // --------------------------------------------------
      // 3. APPLY STRUCTURAL COMPRESSION
      // --------------------------------------------------

      // Disable incremental updates. This allows the document to be
      // rewritten instead of appending a new revision to the original.
      sourceDocument.fileStructure.incrementalUpdate = false;

      // Use the strongest available content-stream compression.
      sourceDocument.compressionLevel = PdfCompressionLevel.best;

      onProgress(0.60);

      // --------------------------------------------------
      // 4. SAVE COMPRESSED PDF
      // --------------------------------------------------

      final outputBytes = await sourceDocument.save();

      if (outputBytes.isEmpty) {
        _fail(
          OperationFailureCategory.output,
          'pdf_output_empty',
          'The PDF compressor produced an empty document.',
        );
      }

      final outputFile = File(outputPath);

      await outputFile.writeAsBytes(outputBytes, flush: true);

      if (!await outputFile.exists() || await outputFile.length() <= 0) {
        _fail(
          OperationFailureCategory.output,
          'pdf_output_missing',
          'The compressed PDF could not be saved.',
        );
      }

      onProgress(0.80);

      // --------------------------------------------------
      // 5. REOPEN AND VALIDATE OUTPUT
      // --------------------------------------------------

      outputDocument = PdfDocument(inputBytes: await outputFile.readAsBytes());

      final outputSnapshot = _createSnapshot(outputDocument);

      _validatePreservation(
        original: sourceSnapshot,
        compressed: outputSnapshot,
      );

      onProgress(1.0);

      return outputFile;
    } on OperationFailureException {
      rethrow;
    } catch (error) {
      throw OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.processing,
          code: 'pdf_compression_failed',
          message: "Couldn't safely compress this PDF.",
          technicalDetails: error.toString(),
        ),
      );
    } finally {
      // Always release the PDF document resources.
      outputDocument?.dispose();
      sourceDocument?.dispose();
    }
  }

  // ============================================================
  // DOCUMENT SNAPSHOT
  // ============================================================

  static _PdfSnapshot _createSnapshot(PdfDocument document) {
    final pageTexts = <String>[];

    final extractor = PdfTextExtractor(document);

    for (var i = 0; i < document.pages.count; i++) {
      final text = extractor.extractText(startPageIndex: i, endPageIndex: i);

      pageTexts.add(_normalizeText(text));
    }

    var annotationCount = 0;

    for (var i = 0; i < document.pages.count; i++) {
      annotationCount += document.pages[i].annotations.count;
    }

    var hasSignatureFields = false;

    for (var i = 0; i < document.form.fields.count; i++) {
      if (document.form.fields[i] is PdfSignatureField) {
        hasSignatureFields = true;
        break;
      }
    }

    return _PdfSnapshot(
      pageCount: document.pages.count,
      formFieldCount: document.form.fields.count,
      bookmarkCount: document.bookmarks.count,
      attachmentCount: document.attachments.count,
      annotationCount: annotationCount,
      pageTexts: pageTexts,
      hasSignatureFields: hasSignatureFields,
    );
  }

  // ============================================================
  // OUTPUT VALIDATION
  // ============================================================

  static void _validatePreservation({
    required _PdfSnapshot original,
    required _PdfSnapshot compressed,
  }) {
    if (compressed.pageCount != original.pageCount) {
      _fail(
        OperationFailureCategory.output,
        'pdf_page_count_changed',
        'The compressed PDF did not preserve the original page count.',
      );
    }

    if (compressed.pageTexts.length != original.pageTexts.length) {
      _fail(
        OperationFailureCategory.output,
        'pdf_text_pages_changed',
        'The compressed PDF did not preserve its original text pages.',
      );
    }

    for (var i = 0; i < original.pageTexts.length; i++) {
      if (original.pageTexts[i] != compressed.pageTexts[i]) {
        _fail(
          OperationFailureCategory.output,
          'pdf_text_content_changed',
          'The compressed PDF did not preserve the selectable text '
              'on page ${i + 1}.',
        );
      }
    }

    if (compressed.formFieldCount != original.formFieldCount) {
      _fail(
        OperationFailureCategory.output,
        'pdf_form_fields_changed',
        'The compressed PDF did not preserve all interactive form fields.',
      );
    }

    if (compressed.bookmarkCount != original.bookmarkCount) {
      _fail(
        OperationFailureCategory.output,
        'pdf_bookmarks_changed',
        'The compressed PDF did not preserve the original bookmarks.',
      );
    }

    if (compressed.attachmentCount != original.attachmentCount) {
      _fail(
        OperationFailureCategory.output,
        'pdf_attachments_changed',
        'The compressed PDF did not preserve all embedded attachments.',
      );
    }

    if (compressed.annotationCount != original.annotationCount) {
      _fail(
        OperationFailureCategory.output,
        'pdf_annotations_changed',
        'The compressed PDF did not preserve all annotations and links.',
      );
    }
  }

  // ============================================================
  // HELPERS
  // ============================================================

  static String _normalizeText(String text) {
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static Never _fail(
    OperationFailureCategory category,
    String code,
    String message, [
    String? technicalDetails,
  ]) {
    throw OperationFailureException(
      OperationFailure(
        category: category,
        code: code,
        message: message,
        technicalDetails: technicalDetails,
      ),
    );
  }
}
