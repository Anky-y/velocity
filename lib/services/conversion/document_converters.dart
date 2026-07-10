import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart' show Size, Rect;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:flutter_native_html_to_pdf/flutter_native_html_to_pdf.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart'; // 🚀 Re-using your PDF engine tools

class DocumentConverters {
  static WebViewController? _activeController;

  static Future<File> convertDocumentFormat({
    required String filePath,
    required String outputPath,
    required String targetExtension,
    void Function(double progress)? onProgress,
  }) async {
    final cleanSourceExt = p
        .extension(filePath)
        .toLowerCase()
        .replaceAll('.', '')
        .trim();
    final cleanTargetExt = targetExtension.toLowerCase().trim();

    // High-level pipeline pattern matching
    if (cleanSourceExt == 'pdf' && cleanTargetExt == 'txt') {
      return await _executePdfToTxt(filePath, outputPath, onProgress);
    } else if (cleanSourceExt == 'txt' && cleanTargetExt == 'pdf') {
      return await _executeTxtToPdf(filePath, outputPath, onProgress);
    } else if (cleanSourceExt == 'docx' && cleanTargetExt == 'pdf') {
      return await _executeDocxToPdf(filePath, outputPath, onProgress);
    } else {
      throw Exception(
        "Unsupported document pipeline pair: .$cleanSourceExt ➔ .$cleanTargetExt",
      );
    }
  }

  /// 📄 pipeline: PDF ➔ Plain Text
  /// 📄 pipeline: PDF ➔ Plain Text (Layout & Whitespace Aware)
  static Future<File> _executePdfToTxt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    print("🚀 [CONVERTER] Running advanced geometric text reconstruction...");
    onProgress?.call(0.1);

    final List<int> bytes = await File(inputPath).readAsBytes();
    onProgress?.call(0.3);

    final PdfDocument loadedDocument = PdfDocument(inputBytes: bytes);
    onProgress?.call(0.5);

    final PdfTextExtractor extractor = PdfTextExtractor(loadedDocument);
    final List<TextLine> textLines = extractor.extractTextLines();
    onProgress?.call(0.8);

    if (textLines.isEmpty) {
      loadedDocument.dispose();
      onProgress?.call(1.0);
      return await File(outputPath).writeAsString('');
    }

    final StringBuffer reconstructedText = StringBuffer();
    TextLine? previousLine;

    // 1. Establish the minimum left boundary of the PDF to calculate relative indentations
    double globalMinLeft = double.infinity;
    for (final line in textLines) {
      if (line.text.trim().isNotEmpty && line.bounds.left < globalMinLeft) {
        globalMinLeft = line.bounds.left;
      }
    }
    if (globalMinLeft == double.infinity) globalMinLeft = 0;

    // 2. Geometrically parse the text lines
    for (int i = 0; i < textLines.length; i++) {
      final currentLine = textLines[i];
      final String currentText = currentLine.text;

      // Skip structural lines that are pure whitespace filler
      if (currentText.trim().isEmpty) continue;

      if (previousLine != null) {
        final double currentTop = currentLine.bounds.top;
        final double previousTop = previousLine.bounds.top;
        final double previousBottom = previousLine.bounds.bottom;
        final double avgLineHeight =
            (currentLine.bounds.height + previousLine.bounds.height) / 2;

        // CASE A: Page Break Detection
        // If the coordinate system suddenly resets high up on the canvas, we crossed into a new page.
        if (currentTop < previousTop - 150) {
          reconstructedText.write(
            '\n\n',
          ); // Gracefully drop to a new paragraph block on page swap
        }
        // CASE B: Side-by-Side or Column Layout Alignment
        // If lines share almost the exact same vertical plane, keep them on the same line.
        else if ((currentTop - previousTop).abs() <= 4) {
          if (!reconstructedText.toString().endsWith(' ') &&
              !currentText.startsWith(' ')) {
            reconstructedText.write(' ');
          }
        }
        // CASE C: Structural Paragraphs / Significant Vertical Gaps
        // If the gap between the last line and current line exceeds standard layout spacing rules.
        else if (currentTop - previousBottom >= avgLineHeight * 1.3) {
          reconstructedText.write('\n\n');
        }
        // CASE D: Standard Sequential Line Break
        else {
          reconstructedText.write('\n');
        }
      }

      // 3. Horizontal Indentation Management (Lists, Bullet offsets, Nested Blocks)
      // Only apply indent spacers if this line is starting a fresh horizontal run.
      final bool isFreshLine =
          previousLine == null ||
          (currentLine.bounds.top - previousLine.bounds.top).abs() > 4;

      if (isFreshLine) {
        final double relativeLeftOffset =
            currentLine.bounds.left - globalMinLeft;
        // If the element is visibly pushed rightward compared to the page origin point
        if (relativeLeftOffset > 12) {
          // Approximate standard tab spacings (roughly 1 space per 4-5 structural layout points)
          final int spaceCount = (relativeLeftOffset / 4.5).round();
          reconstructedText.write(' ' * spaceCount);
        }
      }

      // 4. Commit the structural text segment to stream
      reconstructedText.write(currentText);
      previousLine = currentLine;
    }

    // Save out fully restructured document output
    final File outputFile = File(outputPath);
    await outputFile.writeAsString(reconstructedText.toString());

    loadedDocument.dispose();
    onProgress?.call(1.0);

    print("🎉 [CONVERTER] Full layout restoration complete.");
    return outputFile;
  }

  /// 📝 pipeline: Plain Text ➔ PDF Layout
  static Future<File> _executeTxtToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      onProgress?.call(0.1);

      // 1. Read string using the input path string
      String rawText = await File(inputPath).readAsString();
      onProgress?.call(0.3);

      // Clean out the Private Use Area ghost characters
      String sanitizedText = rawText.replaceAll(RegExp(r'[\uF000-\uF8FF]'), '');
      onProgress?.call(0.5);

      PdfDocument document = PdfDocument();
      PdfPage page = document.pages.add();

      final ByteData fontData = await rootBundle.load(
        'assets/fonts/Roboto/Roboto-VariableFont_wdth,wght.ttf',
      );
      final List<int> fontBytes = fontData.buffer.asUint8List(
        fontData.offsetInBytes,
        fontData.lengthInBytes,
      );

      PdfFont betterFont = PdfTrueTypeFont(fontBytes, 12);

      PdfTextElement textElement = PdfTextElement(
        text: sanitizedText,
        font: betterFont,
        brush: PdfBrushes.black,
      );

      PdfLayoutFormat layoutFormat = PdfLayoutFormat(
        layoutType: PdfLayoutType.paginate,
        breakType: PdfLayoutBreakType.fitPage,
      );

      onProgress?.call(0.7);
      textElement.draw(
        page: page,
        bounds: Rect.fromLTWH(
          0,
          0,
          page.getClientSize().width,
          page.getClientSize().height,
        ),
        format: layoutFormat,
      );

      final List<int> pdfBytes = await document.save();
      document.dispose();

      final File outputFile = File(outputPath);
      await outputFile.writeAsBytes(pdfBytes);

      onProgress?.call(1.0);
      print("🎉 [CONVERTER] High-res PDF generated successfully!");

      return outputFile;
    } catch (e, stacktrace) {
      print("❌ CRITICAL: Better Font pipeline failed.");
      print("Error details: $e");
      print("Stacktrace: $stacktrace");
      rethrow;
    }
  }

  /// 🌐 pipeline: DOCX ➔ Webview Layout Engine ➔ Native OS PDF Print Engine
  static Future<File> _executeDocxToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    print("🚀 [CONVERTER] Starting Mammoth pipeline execution for: $inputPath");
    final completer = Completer<String>();
    onProgress?.call(0.05);

    try {
      final fileBytes = await File(inputPath).readAsBytes();
      final base64Document = base64Encode(fileBytes);
      onProgress?.call(0.1);

      _activeController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..addJavaScriptChannel(
          'DocxBridge',
          onMessageReceived: (JavaScriptMessage message) {
            if (message.message.startsWith("ERROR:")) {
              completer.completeError(Exception(message.message));
            } else {
              completer.complete(message.message);
            }
          },
        );
      onProgress?.call(0.2);

      await _activeController!.loadFlutterAsset('assets/converter/index.html');
      onProgress?.call(0.3);

      await Future.delayed(const Duration(milliseconds: 800));
      onProgress?.call(0.4);

      await _activeController!.runJavaScript(
        "convertDocxBytesToHtml('$base64Document');",
      );
      onProgress?.call(0.5);

      final htmlOutput = await completer.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () =>
            throw TimeoutException("The Mammoth conversion engine timed out."),
      );
      onProgress?.call(0.7);

      final structuredHtml =
          """
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <style>
    * {
      -webkit-print-color-adjust: exact !important;
      print-color-adjust: exact !important;
      box-sizing: border-box !important;
    }
    @page { margin: 15mm !important; }
    html, body { background-color: #ffffff !important; margin: 0px !important; padding: 0px !important; height: auto !important; }
    .docx-wrapper { background: transparent !important; padding: 0px !important; margin: 0px !important; height: auto !important; display: block !important; }
    .docx { background-color: #ffffff !important; box-shadow: none !important; width: 100% !important; max-width: 100% !important; height: auto !important; padding: 10px !important; margin: 0px auto !important; display: block !important; }
    .docx section, .docx-page { background: transparent !important; box-shadow: none !important; width: 100% !important; height: auto !important; margin: 0px 0px 20px 0px !important; page-break-inside: auto !important; }
    .docx-textbox-content, .docx-textbox-content p, .docx-textbox-content span { color: #111111 !important; }
    img { max-width: 100% !important; height: auto !important; display: block !important; }
    .docx table { width: 100% !important; max-width: 100% !important; border-collapse: collapse !important; page-break-inside: auto !important; }
    tr { page-break-inside: avoid !important; page-break-after: auto !important; }
  </style>
</head>
<body>$htmlOutput</body>
</html>
""";
      onProgress?.call(0.8);

      final converter = HtmlToPdfConverter();
      final pdfBytes = await converter.convertHtmlToPdfBytes(
        html: structuredHtml,
      );
      onProgress?.call(0.9);

      final outputFile = File(outputPath);
      await outputFile.writeAsBytes(pdfBytes);
      onProgress?.call(1.0);

      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [CONVERTER CRASH] $e\n$stacktrace");
      rethrow;
    }
  }
}
