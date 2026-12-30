import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart' show Size, Rect, debugPrint;
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:excel_plus/excel_plus.dart' as pkg_excel;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf_pdf;
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;
import 'package:velocity/data/conversion_format_registry.dart';
import 'package:velocity/services/conversion/image_converters.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:flutter_native_html_to_pdf/flutter_native_html_to_pdf.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;
import 'package:image/image.dart' as img;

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

    final sourceCategory = FormatRegistry.extensionToCategory[cleanSourceExt];
    final targetCategory = FormatRegistry.extensionToCategory[cleanTargetExt];

    if (sourceCategory == null || targetCategory == null) {
      throw Exception(
        "Unsupported format pair: .$cleanSourceExt ➔ .$cleanTargetExt",
      );
    }

    // 🛑 CRITICAL GUARDRAIL: The output target MUST always be a document category format
    if (targetCategory != 'document') {
      throw Exception(
        "Pipeline Rejected: DocumentConverters can only generate document outputs. "
        "Attempted to output a ($targetCategory) format.",
      );
    }

    // 🎯 Pattern Match Tuple: (Source Category, Specific Source Extension, Specific Target Extension)
    switch ((sourceCategory, cleanSourceExt, cleanTargetExt)) {
      // ==========================================
      // 🖼️ IMAGE INPUTS ➔ DOCUMENT OUTPUTS
      // ==========================================
      case ('image', _, 'pdf'):
        return await _executeImageToPdf(filePath, outputPath, onProgress);
      case ('image', _, 'txt'):
        return await _executeImageToTxtOCR(filePath, outputPath, onProgress);
      case ('image', _, 'docx'):
        return await _executeImageToDocxOCR(filePath, outputPath, onProgress);

      // // ==========================================
      // // 🎥 VIDEO INPUTS ➔ DOCUMENT OUTPUTS
      // // ==========================================
      // case ('video', _, 'txt' || 'md' || 'srt' || 'vtt'):
      //   return await _executeMediaToTextTranscript(
      //     filePath,
      //     outputPath,
      //     cleanTargetExt,
      //     onProgress,
      //   );

      // // ==========================================
      // // 🎵 AUDIO INPUTS ➔ DOCUMENT OUTPUTS
      // // ==========================================
      // case ('audio', _, 'txt' || 'md' || 'srt' || 'vtt'):
      //   return await _executeMediaToTextTranscript(
      //     filePath,
      //     outputPath,
      //     cleanTargetExt,
      //     onProgress,
      //   );

      // ==========================================
      // 📄 PURE DOCUMENT ➔ DOCUMENT TRANSLATIONS
      // ==========================================
      // PDF Source
      case ('document', 'pdf', 'txt'):
        return await _executePdfToTxt(filePath, outputPath, onProgress);

      // TXT Source
      case ('document', 'txt', 'pdf'):
        return await _executeTxtToPdf(filePath, outputPath, onProgress);
      case ('document', 'txt', 'docx'):
        return await _executeTxtToDocx(filePath, outputPath, onProgress);
      case ('document', 'txt', 'html'):
        return await _executeTxtToHtml(filePath, outputPath, onProgress);

      // DOCX Source
      case ('document', 'docx', 'pdf'):
        return await _executeDocxToPdf(filePath, outputPath, onProgress);
      case ('document', 'docx', 'txt'):
        return await _executeDocxToTxt(filePath, outputPath, onProgress);

      // HTML Source
      case ('document', 'html', 'pdf'):
        return await _executeHtmlToPdf(filePath, outputPath, onProgress);
      case ('document', 'html', 'txt'):
        return await _executeHtmlToTxt(filePath, outputPath, onProgress);

      // Markdown Sources
      case ('document', 'md' || 'mkd', 'html'):
        return await _executeMarkdownToHtml(filePath, outputPath, onProgress);
      case ('document', 'md' || 'mkd', 'pdf'):
        return await _executeMarkdownToPdf(filePath, outputPath, onProgress);
      case ('document', 'md' || 'mkd', 'txt'):
        return await _executeMarkdownToTxt(filePath, outputPath, onProgress);

      // Spreadsheet / Tabular Data Sources
      case ('document', 'csv', 'xlsx'):
        return await _executeCsvToXlsx(filePath, outputPath, onProgress);
      case ('document', 'csv', 'pdf'):
        return await _executeCsvToPdf(filePath, outputPath, onProgress);
      case ('document', 'csv', 'txt'):
        return await _executeCsvToTxt(filePath, outputPath, onProgress);
      case ('document', 'xlsx', 'csv'):
        return await _executeXlsxToCsv(filePath, outputPath, onProgress);
      case ('document', 'xlsx', 'pdf'):
        return await _executeXlsxToPdf(filePath, outputPath, onProgress);

      // Subtitle Script Interchanges
      case ('document', 'srt', 'txt'):
        return await _executeSrtToTxt(filePath, outputPath, onProgress);
      case ('document', 'srt', 'vtt'):
        return await _executeSrtToVtt(filePath, outputPath, onProgress);
      case ('document', 'vtt', 'txt'):
        return await _executeVttToTxt(filePath, outputPath, onProgress);
      case ('document', 'vtt', 'srt'):
        return await _executeVttToSrt(filePath, outputPath, onProgress);

      default:
        throw Exception(
          "No structural document pipeline built for: .$cleanSourceExt ➔ .$cleanTargetExt",
        );
    }
  }

  // =========================================================================
  // CORE ENGINE WORKERS (Alphabetical / Category Organized)
  // =========================================================================

  /// 🎵/🎥 Core Pipeline: Audio/Video ➔ Text/Markdown/Subtitles (AI Transcription Adapter)
  /// 🖼️ Core Pipeline: Image ➔ Plain Text (Optical Character Recognition)
  static Future<File> _executeImageToTxtOCR(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      onProgress?.call(0.2);

      final extractedText = await _recognizeImageText(inputPath);

      onProgress?.call(0.8);

      final outputFile = File(outputPath);

      await outputFile.writeAsString(extractedText, flush: true);

      onProgress?.call(1.0);

      return outputFile;
    } catch (e, stacktrace) {
      debugPrint("OCR TXT CRASH: $e\n$stacktrace");
      rethrow;
    }
  }

  /// 🖼️ Core Pipeline: Image ➔ Editable Word Doc (OCR to Rich Text Layout)
  static Future<File> _executeImageToDocxOCR(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [IMAGE DOCX OCR] Initializing image layout synthesis pipeline...",
      );
      onProgress?.call(0.1);

      // 1. Extract text using the shared OCR helper.
      final String extractedText = await _recognizeImageText(inputPath);

      onProgress?.call(0.5);

      if (extractedText.trim().isEmpty) {
        throw Exception(
          "OCR engine could not locate readable text within the source image.",
        );
      }

      // 2. Synthesize Open XML Paragraph Formats
      final buffer = StringBuffer();
      buffer.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
      buffer.write(
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">',
      );
      buffer.write('<w:body>');

      // Convert structural layout text baselines to explicit paragraph objects
      final List<String> paragraphBlocks = const LineSplitter().convert(
        extractedText,
      );
      for (String textLine in paragraphBlocks) {
        // Sanitize special character sequences to prevent XML parser breaking exceptions
        final String escapedLine = textLine
            .replaceAll('&', '&amp;')
            .replaceAll('<', '&lt;')
            .replaceAll('>', '&gt;')
            .replaceAll('"', '&quot;')
            .replaceAll("'", '&apos;');

        buffer.write('<w:p><w:r><w:t>$escapedLine</w:t></w:r></w:p>');
      }

      buffer.write('</w:body></w:document>');
      onProgress?.call(0.7);

      // 3. Assemble the compliant uncompressed Microsoft Office container zip package structure
      final Archive archive = Archive();

      // Establish explicit MIME schema mappings
      const String contentTypesXml =
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '</Types>';

      // Establish root relationship linkages
      const String relsXml =
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
          '</Relationships>';

      archive.addFile(
        ArchiveFile(
          '[Content_Types].xml',
          utf8.encode(contentTypesXml).length,
          utf8.encode(contentTypesXml),
        ),
      );
      archive.addFile(
        ArchiveFile(
          '_rels/.rels',
          utf8.encode(relsXml).length,
          utf8.encode(relsXml),
        ),
      );

      final String coreDocXml = buffer.toString();
      archive.addFile(
        ArchiveFile(
          'word/document.xml',
          utf8.encode(coreDocXml).length,
          utf8.encode(coreDocXml),
        ),
      );
      onProgress?.call(0.8);

      // 4. Compress the final structure into a binary bytecode stream array
      final List<int>? zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null)
        throw Exception(
          "Failed to serialize underlying raw binary data to open XML target compilation package.",
        );
      onProgress?.call(0.9);

      // 5. Output file write execution
      final File outputFile = File(outputPath);
      await outputFile.writeAsBytes(zipBytes, flush: true);

      onProgress?.call(1.0);
      print(
        "🎉 [IMAGE DOCX OCR] OpenXML document generated and exported successfully.",
      );
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [OCR DOCX CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📊 Core Pipeline: CSV Sheet ➔ Excel Workbook Grid System
  static Future<File> _executeCsvToXlsx(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [SPREADSHEET] Packaging flat database elements into compound workbook structure...",
      );
      onProgress?.call(0.1);

      final File csvFile = File(inputPath);
      if (!await csvFile.exists())
        throw Exception(
          "Target system cannot locate source CSV metadata entry.",
        );

      // 1. Read flat relational database vectors
      final String rawCsv = await csvFile.readAsString();
      final List<String> lines = const LineSplitter().convert(rawCsv);
      onProgress?.call(0.3);

      // 2. Initialize the Syncfusion Native Dart Workbook Architecture
      final xlsio.Workbook workbook = xlsio.Workbook();
      final xlsio.Worksheet sheet = workbook.worksheets[0];

      // 3. Sequentially populate multi-dimensional grid structures
      int totalLines = lines.length;
      for (int rowIndex = 0; rowIndex < totalLines; rowIndex++) {
        final String currentLine = lines[rowIndex];

        // Split flat arrays on comma bounds (supports standard structural data maps)
        final List<String> columns = currentLine.split(',');

        for (int colIndex = 0; colIndex < columns.length; colIndex++) {
          // XlsIO cells use a 1-indexed range matrix framework
          sheet
              .getRangeByIndex(rowIndex + 1, colIndex + 1)
              .setText(columns[colIndex]);
        }

        // Emit granular micro-progress steps to UI layout streams safely
        if (rowIndex % 25 == 0 || rowIndex == totalLines - 1) {
          double incrementalValue = 0.3 + (0.5 * (rowIndex / totalLines));
          onProgress?.call(incrementalValue);
        }
      }
      onProgress?.call(0.8);

      // 4. Save and assemble compound binary data stream fields
      final List<int> excelBinaryBytes = workbook.saveAsStream();
      workbook
          .dispose(); // Release file memory structures to protect system RAM bounds
      onProgress?.call(0.9);

      // 5. Flash byte streams directly onto disk architecture
      final File outputFile = File(outputPath);
      await outputFile.writeAsBytes(excelBinaryBytes, flush: true);

      onProgress?.call(1.0);
      print("🎉 [SPREADSHEET] Excel grid compilation complete.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [CSV TO XLSX CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📊 Core Pipeline: CSV Sheet ➔ Vector Rendered PDF Data Tables
  static Future<File> _executeCsvToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [CSV TO PDF] Parsing cells into canvas layout grid matrices...",
      );
      onProgress?.call(0.1);

      final File csvFile = File(inputPath);
      if (!await csvFile.exists())
        throw Exception(
          "Target system cannot locate source CSV metadata entry.",
        );

      final String rawCsv = await csvFile.readAsString();
      final List<String> lines = const LineSplitter().convert(rawCsv);
      if (lines.isEmpty)
        throw Exception(
          "Source dataset layout initialization matrix contains zero lines.",
        );
      onProgress?.call(0.3);

      final PdfDocument document = PdfDocument();
      final PdfPage page = document.pages.add();
      final PdfGrid grid = PdfGrid();

      // Advanced layout regex string parser tracking commas while ignoring matches bound within quotes
      final RegExp csvSplitter = RegExp(r',(?=(?:[^"]*"[^"]*")*[^"]*$)');

      // 1. Scan the sequential lines to dynamically extract the maximum structural column requirement
      int calculatedMaxColumns = 0;
      final List<List<String>> matrixBuffer = [];

      for (var line in lines) {
        final List<String> processedCells = line
            .split(csvSplitter)
            .map((cell) => cell.replaceAll('"', '').trim())
            .toList();

        matrixBuffer.add(processedCells);
        if (processedCells.length > calculatedMaxColumns) {
          calculatedMaxColumns = processedCells.length;
        }
      }
      onProgress?.call(0.5);

      // 2. Set dynamic layout grid architecture dimensions
      grid.columns.add(count: calculatedMaxColumns);

      // 3. Inject matrix rows natively into Syncfusion structural table cells
      for (var cells in matrixBuffer) {
        final PdfGridRow row = grid.rows.add();
        for (int cellIndex = 0; cellIndex < cells.length; cellIndex++) {
          row.cells[cellIndex].value = cells[cellIndex];
        }
      }
      onProgress?.call(0.7);

      // 4. Map the layout dynamically across active page printable margin bounds
      grid.draw(
        page: page,
        bounds: Rect.fromLTWH(
          0,
          0,
          page.getClientSize().width,
          page.getClientSize().height,
        ),
      );
      onProgress?.call(0.8);

      // 5. Package output binary structure metrics onto storage systems
      final List<int> pdfBytes = await document.save();
      document.dispose();

      final File outputFile = File(outputPath);
      await outputFile.writeAsBytes(pdfBytes, flush: true);

      onProgress?.call(1.0);
      print("🎉 [CSV TO PDF] Document structure matrix compiled successfully.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [CSV TO PDF CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📊 Core Pipeline: CSV Sheet ➔ Tab-Spaced Readable Log Layout
  static Future<File> _executeCsvToTxt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [CSV TO TXT] Compiling tab-spaced structured readable log file...",
      );
      onProgress?.call(0.1);

      final File csvFile = File(inputPath);
      if (!await csvFile.exists())
        throw Exception(
          "Target system cannot locate source CSV metadata entry.",
        );

      final String csvData = await csvFile.readAsString();
      final List<String> lines = const LineSplitter().convert(csvData);
      onProgress?.call(0.4);

      final RegExp csvSplitter = RegExp(r',(?=(?:[^"]*"[^"]*")*[^"]*$)');
      final StringBuffer stringBuilder = StringBuffer();
      final int totalLinesCount = lines.length;

      // Map across structural data fields line by line
      for (int i = 0; i < totalLinesCount; i++) {
        // Parse segments securely to protect inline sentence breaks
        final List<String> formattedColumns = lines[i]
            .split(csvSplitter)
            .map((cell) => cell.replaceAll('"', '').trim())
            .toList();

        // Output cleaner structural column margins using structural string tabulation
        stringBuilder.writeln(formattedColumns.join('\t\t'));

        // Handle performance rendering steps smoothly
        if (i % 50 == 0 || i == totalLinesCount - 1) {
          double scaleFactor = 0.4 + (0.5 * (i / totalLinesCount));
          onProgress?.call(scaleFactor);
        }
      }

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(stringBuilder.toString(), flush: true);

      onProgress?.call(1.0);
      print(
        "🎉 [CSV TO TXT] Tabulation layout serialization conversion complete.",
      );
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [CSV TO TXT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📄 Core Pipeline: DOCX ➔ Stripped Plain Text Layout
  static Future<File> _executeDocxToTxt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print("🚀 [DOCX TO TXT] Extracting OpenXML structural XML sub-files...");
      onProgress?.call(0.1);

      final File file = File(inputPath);
      if (!await file.exists())
        throw Exception("Target system cannot locate source DOCX file entry.");

      final Uint8List bytes = await file.readAsBytes();
      onProgress?.call(0.3);

      // A .docx file is a compressed zip folder container. Decouple it to extract raw text nodes.
      final Archive archive = ZipDecoder().decodeBytes(bytes);
      String xmlContent = "";

      for (final ArchiveFile archiveFile in archive) {
        if (archiveFile.isFile && archiveFile.name == 'word/document.xml') {
          xmlContent = utf8.decode(archiveFile.content as List<int>);
          break;
        }
      }

      if (xmlContent.isEmpty) {
        throw Exception(
          "Invalid DOCX container: Missing baseline text payload (word/document.xml).",
        );
      }
      onProgress?.call(0.6);

      // Inject clear formatting tokens into structural blocks to preserve spacing boundaries layout
      final String formattedXml = xmlContent
          .replaceAll(
            '</w:p>',
            '<w:t>\n</w:t>',
          ) // Map explicit closing paragraph sections to real newlines
          .replaceAll(
            '<w:br/>',
            '<w:t>\n</w:t>',
          ); // Map internal manual soft carriage line breaks

      // Target text tags exclusively to ignore background styling markup attributes
      final RegExp wordTextRegex = RegExp(r'<w:t[^>]*>(.*?)</w:t>');
      final Iterable<RegExpMatch> matches = wordTextRegex.allMatches(
        formattedXml,
      );

      final StringBuffer textBuilder = StringBuffer();
      for (final RegExpMatch match in matches) {
        if (match.group(1) != null) {
          textBuilder.write(match.group(1));
        }
      }
      onProgress?.call(0.8);

      // Translate escaped XML syntax configurations back to native plain characters
      final String documentText = textBuilder
          .toString()
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&apos;', "'");

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(documentText.trim(), flush: true);

      onProgress?.call(1.0);
      print("🎉 [DOCX TO TXT] Text serialization conversion complete.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [DOCX TO TXT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 🌐 Core Pipeline: HTML Markup ➔ Native Print Canvas PDF Document
  static Future<File> _executeHtmlToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print("🚀 [HTML TO PDF] Reading DOM data tree for canvas projection...");
      onProgress?.call(0.1);

      final File htmlFile = File(inputPath);
      if (!await htmlFile.exists())
        throw Exception(
          "Target system cannot locate source HTML document context.",
        );

      final String htmlContent = await htmlFile.readAsString();
      onProgress?.call(0.4);

      // Utilize the native web view render system to preserve CSS/Flexbox structures accurately
      final HtmlToPdfConverter converter = HtmlToPdfConverter();

      // Process layout parsing directly into raw device byte buffers
      final Uint8List pdfBytes = await converter.convertHtmlToPdfBytes(
        html: htmlContent,
      );
      onProgress?.call(0.8);

      if (pdfBytes.isEmpty) {
        throw Exception(
          "Native platform web engine failed to serialize layout context vectors to PDF data.",
        );
      }

      final File outputFile = File(outputPath);
      await outputFile.writeAsBytes(pdfBytes, flush: true);

      onProgress?.call(1.0);
      print("🎉 [HTML TO PDF] Document container printed successfully.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [HTML TO PDF CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 🌐 Core Pipeline: HTML Markup ➔ Stripped Structural Paragraph Stream
  static Future<File> _executeHtmlToTxt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print("🚀 [HTML TO TXT] Stripping markup DOM trees to text streams...");
      onProgress?.call(0.1);

      final File htmlFile = File(inputPath);
      if (!await htmlFile.exists())
        throw Exception(
          "Target system cannot locate source HTML document context.",
        );

      final String htmlString = await htmlFile.readAsString();
      onProgress?.call(0.4);

      // 1. Purge destructive scripting segments and style block contents
      String cleanedText = htmlString
          .replaceAll(
            RegExp(r'<style[^>]*>[\s\S]*?<\/style>', caseSensitive: false),
            '',
          )
          .replaceAll(
            RegExp(r'<script[^>]*>[\s\S]*?<\/script>', caseSensitive: false),
            '',
          );

      // 2. Map structural layout tags to explicit semantic carriage line breaks
      cleanedText = cleanedText
          .replaceAll(
            RegExp(
              r'<(p|div|h1|h2|h3|h4|h5|h6|tr|li)[^>]*>',
              caseSensitive: false,
            ),
            '\n',
          )
          .replaceAll(RegExp(r'<br\s*\/?>', caseSensitive: false), '\n');

      onProgress?.call(0.6);

      // 3. Remove all remaining generic structural tag delimiters
      cleanedText = cleanedText.replaceAll(RegExp(r'<[^>]*>'), ' ');

      // 4. Translate web character entity codes back into native punctuation glyphs
      cleanedText = cleanedText
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&apos;', "'")
          .replaceAll('&#39;', "'");

      // 5. Compress internal redundant overlapping whitespace gaps
      cleanedText = cleanedText.replaceAll(RegExp(r'[ \t]+'), ' ');

      // Split by line to clean out trailing margins and skip orphaned lines
      final List<String> lines = const LineSplitter().convert(cleanedText);
      final StringBuffer textBuffer = StringBuffer();

      for (String line in lines) {
        final String trimmedLine = line.trim();
        if (trimmedLine.isNotEmpty) {
          textBuffer.writeln(trimmedLine);
        }
      }
      onProgress?.call(0.8);

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(textBuffer.toString().trim(), flush: true);

      onProgress?.call(1.0);
      print(
        "🎉 [HTML TO TXT] Markup successfully parsed down to pure plain text strings.",
      );
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [HTML TO TXT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📝 Core Pipeline: Markdown Note ➔ Full HTML Document Layout
  static Future<File> _executeMarkdownToHtml(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [MD TO HTML] Parsing structural Markdown down to HTML5 layouts...",
      );
      onProgress?.call(0.1);

      final File mdFile = File(inputPath);
      if (!await mdFile.exists())
        throw Exception("Target system cannot locate source Markdown asset.");

      final String markdownData = await mdFile.readAsString();
      onProgress?.call(0.4);

      // Convert raw markdown blocks into fully formatted HTML tag sequences natively
      final String parsedHtmlBody = md.markdownToHtml(
        markdownData,
        extensionSet: md
            .ExtensionSet
            .gitHubFlavored, // Activates checklist/table matrix parsing supports
      );
      onProgress?.call(0.7);

      // Encapsulate raw structures inside standard boilerplate sheets so downstream engines render them layout-stable
      final StringBuffer htmlWrapper = StringBuffer();
      htmlWrapper.write('<!DOCTYPE html><html><head><meta charset="utf-8">');
      htmlWrapper.write(
        '<style>body{font-family:sans-serif;line-height:1.6;padding:20px;color:#333;}table{border-collapse:collapse;width:100%;margin-bottom:16px;}th,td{border:1px solid #ddd;padding:8px;}th{background-color:#f5f5f5;}</style>',
      );
      htmlWrapper.write('</head><body>');
      htmlWrapper.write(parsedHtmlBody);
      htmlWrapper.write('</body></html>');

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(htmlWrapper.toString(), flush: true);

      onProgress?.call(1.0);
      print("🎉 [MD TO HTML] Markdown elements converted successfully.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [MD TO HTML CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📝 Core Pipeline: Markdown Note ➔ Native PDF Canvas Engine Printout
  static Future<File> _executeMarkdownToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    final String tempHtmlPath = "$inputPath.temp.html";
    try {
      print(
        "🚀 [MD TO PDF] Compiling syntax trees to pipeline layout channels...",
      );
      onProgress?.call(0.1);

      // Step A: Parse structural markdown layout into a standalone HTML package
      await _executeMarkdownToHtml(inputPath, tempHtmlPath, null);
      onProgress?.call(0.4);

      // Step B: Direct downstream pass conversion execution over the native platform WebKit/Blink canvas print bridges
      final File pdfOutput = await _executeHtmlToPdf(
        tempHtmlPath,
        outputPath,
        null,
      );
      onProgress?.call(0.8);

      onProgress?.call(1.0);
      print(
        "🎉 [MD TO PDF] Document matrix rendered down to file channels securely.",
      );
      return pdfOutput;
    } catch (e, stacktrace) {
      print("🚨 [MD TO PDF CRASH] $e\n$stacktrace");
      rethrow;
    } finally {
      // Robust garbage collection: Ensure volatile temporary file footprints are expunged from device memory instantly
      final File tempFile = File(tempHtmlPath);
      if (await tempFile.exists()) {
        await tempFile.delete();
        print(
          "🧹 [MD TO PDF CLEANUP] Volatile local temporary file buffer erased cleanly.",
        );
      }
    }
  }

  /// 📝 Core Pipeline: Markdown Note ➔ Stripped Flat Plain Text Scope
  static Future<File> _executeMarkdownToTxt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [MD TO TXT] Stripping formatting tokens from markdown document...",
      );
      onProgress?.call(0.1);

      final File mdFile = File(inputPath);
      if (!await mdFile.exists())
        throw Exception("Target system cannot locate source Markdown asset.");

      final String mdText = await mdFile.readAsString();
      onProgress?.call(0.3);

      // 1. Strip block level code sequences completely to avoid junk printouts
      String cleanTxt = mdText.replaceAll(RegExp(r'```[\s\S]*?```'), '');

      // 2. Resolve image and link brackets to isolate textual labels exclusively
      cleanTxt = cleanTxt.replaceAll(
        RegExp(r'!\[([^\]]*)\]\([^\)]+\)'),
        '\$1',
      ); // Images
      cleanTxt = cleanTxt.replaceAll(
        RegExp(r'\[([^\]]+)\]\([^\)]+\)'),
        '\$1',
      ); // Links
      onProgress?.call(0.5);

      // 3. Remove Header structural tokens from line starts
      cleanTxt = cleanTxt.replaceAll(RegExp(r'^#+\s+', multiLine: true), '');

      // 4. Clean out list bullet markers while maintaining item text alignments
      cleanTxt = cleanTxt.replaceAll(
        RegExp(r'^[ \t]*([\*\-\+]|\d+\.)[ \t]+', multiLine: true),
        '',
      );

      // 5. Purge inline typography decoration elements (Bold, Italic, Strikethrough, Code)
      cleanTxt = cleanTxt.replaceAll(RegExp(r'[\*\_`~]'), '');
      onProgress?.call(0.7);

      // 6. Split lines to sanitize stray padding offsets cleanly
      final List<String> lines = const LineSplitter().convert(cleanTxt);
      final StringBuffer textBuffer = StringBuffer();

      for (String line in lines) {
        final String trimmedLine = line.trim();
        if (trimmedLine.isNotEmpty) {
          textBuffer.writeln(trimmedLine);
        }
      }
      onProgress?.call(0.9);

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(textBuffer.toString().trim(), flush: true);

      onProgress?.call(1.0);
      print("🎉 [MD TO TXT] Markdown stripped successfully.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [MD TO TXT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 🎬 Core Pipeline: Subtitle SRT Script ➔ Stripped Reading Text Document
  static Future<File> _executeSrtToTxt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [SRT TO TXT] Stripping timeblocks and numbering from subtitle track...",
      );
      onProgress?.call(0.1);

      final File srtFile = File(inputPath);
      if (!await srtFile.exists())
        throw Exception("Target system cannot locate source SRT asset.");

      final String rawSrt = await srtFile.readAsString();
      onProgress?.call(0.3);

      // 1. Unify alternative timestamp arrows to match strict standard notation specifications
      String sanitizedSrt = rawSrt.replaceAll('➔', '-->');

      // 2. Strip standard block metadata headers (Sequence numbers + Time boundaries + Trailing line break)
      final RegExp srtTimelinePattern = RegExp(
        r'^\d+\r?\n\d\d:\d\d:\d\d[,\.]\d\d\d\s+-->\s+\d\d:\d\d:\d\d[,\.]\d\d\d\r?\n',
        multiLine: true,
      );
      sanitizedSrt = sanitizedSrt.replaceAll(srtTimelinePattern, '');
      onProgress?.call(0.6);

      // 3. Remove inline HTML positioning tag attributes often injected into captions (e.g. <i>, <b>, <font>)
      sanitizedSrt = sanitizedSrt.replaceAll(RegExp(r'<[^>]*>'), '');

      // 4. Normalize lingering blank line segments smoothly
      final List<String> scriptLines = const LineSplitter().convert(
        sanitizedSrt,
      );
      final StringBuffer transcriptBuffer = StringBuffer();
      String lastProcessedLine = "";

      for (String line in scriptLines) {
        final String cleanLine = line.trim();
        if (cleanLine.isNotEmpty) {
          // Avoid duplicate looping phrases caused by multi-line subframe refreshes
          if (cleanLine != lastProcessedLine) {
            transcriptBuffer.writeln(cleanLine);
            lastProcessedLine = cleanLine;
          }
        }
      }
      onProgress?.call(0.8);

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(
        transcriptBuffer.toString().trim(),
        flush: true,
      );

      onProgress?.call(1.0);
      print("🎉 [SRT TO TXT] Script parsed into readable conversation flows.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [SRT TO TXT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 🎬 Core Pipeline: Subtitle SRT Script ➔ Web VTT Formatting Converter
  static Future<File> _executeSrtToVtt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [SRT TO VTT] Transpiling timestamp matrices to WebVTT spec standards...",
      );
      onProgress?.call(0.1);

      final File srtFile = File(inputPath);
      if (!await srtFile.exists())
        throw Exception("Target system cannot locate source SRT asset.");

      final String srtContent = await srtFile.readAsString();
      onProgress?.call(0.4);

      // 1. WebVTT requires a clean global descriptor token at the zero index header block
      final StringBuffer vttBuilder = StringBuffer();
      vttBuilder.writeln("WEBVTT\n");

      // 2. Map standard sub-millisecond comma blocks directly to decimal points
      // Example: 00:01:20,450 --> 00:01:23,990 becomes 00:01:20.450 --> 00:01:23.990
      final RegExp timestampCommaRegex = RegExp(r'(\d\d:\d\d:\d\d),(\d\d\d)');

      String convertedBody = srtContent.replaceAllMapped(timestampCommaRegex, (
        match,
      ) {
        return "${match.group(1)}.${match.group(2)}";
      });
      onProgress?.call(0.7);

      // Unify directional arrow layouts if any platforms parsed custom symbols
      convertedBody = convertedBody.replaceAll('➔', '-->');

      vttBuilder.write(convertedBody.trim());
      onProgress?.call(0.9);

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(vttBuilder.toString(), flush: true);

      onProgress?.call(1.0);
      print("🎉 [SRT TO VTT] Remuxing subtitle metadata structures complete.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [SRT TO VTT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📝 Core Pipeline: Plain Text ➔ Structured Word Doc Processing
  static Future<File> _executeTxtToDocx(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [TXT TO DOCX] Synthesizing OpenXML structural container architecture...",
      );
      onProgress?.call(0.1);

      final File txtFile = File(inputPath);
      if (!await txtFile.exists())
        throw Exception("Target system cannot locate source TXT asset layout.");

      final String plainText = await txtFile.readAsString();
      onProgress?.call(0.3);

      // 1. Break the input into explicit lines and escape them to maintain XML structural validity
      final List<String> lines = const LineSplitter().convert(plainText);
      final StringBuffer bodyBuffer = StringBuffer();

      for (String line in lines) {
        final String escapedLine = line
            .replaceAll('&', '&amp;')
            .replaceAll('<', '&lt;')
            .replaceAll('>', '&gt;')
            .replaceAll('"', '&quot;')
            .replaceAll("'", '&apos;');

        // Wrap every text segment inside independent paragraph nodes to preserve line configurations
        bodyBuffer.write('<w:p><w:r><w:t>$escapedLine</w:t></w:r></w:p>');
      }
      onProgress?.call(0.5);

      // 2. Formulate standard OpenXML manifest content metadata blocks
      const String contentTypesXml =
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '</Types>';

      const String relsXml =
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
          '</Relationships>';

      final String documentXml =
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:body>${bodyBuffer.toString()}</w:body>'
          '</w:document>';
      onProgress?.call(0.7);

      // 3. Assemble components inside an in-memory Zip compression envelope framework
      final Archive archive = Archive();

      final List<int> encodedContentTypes = utf8.encode(contentTypesXml);
      archive.addFile(
        ArchiveFile(
          '[Content_Types].xml',
          encodedContentTypes.length,
          encodedContentTypes,
        ),
      );

      final List<int> encodedRels = utf8.encode(relsXml);
      archive.addFile(
        ArchiveFile('_rels/.rels', encodedRels.length, encodedRels),
      );

      final List<int> encodedDoc = utf8.encode(documentXml);
      archive.addFile(
        ArchiveFile('word/document.xml', encodedDoc.length, encodedDoc),
      );
      onProgress?.call(0.8);

      // 4. Serialize structural package elements to disk bytes
      final List<int>? zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null)
        throw Exception(
          "Failed to serialize internal OpenXML data tree to file bytes.",
        );

      final File outputFile = File(outputPath);
      await outputFile.writeAsBytes(zipBytes, flush: true);

      onProgress?.call(1.0);
      print("🎉 [TXT TO DOCX] OpenXML document packaged successfully.");
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [TXT TO DOCX CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📝 Core Pipeline: Plain Text (.txt) ➔ Basic Viewport HTML Document (.html)
  static Future<File> _executeTxtToHtml(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [TXT TO HTML] Transpiling text streams to escaped responsive HTML layouts...",
      );
      onProgress?.call(0.2);

      final File txtFile = File(inputPath);
      if (!await txtFile.exists())
        throw Exception("Target system cannot locate source TXT asset layout.");

      final String textContent = await txtFile.readAsString();
      onProgress?.call(0.5);

      // Escape raw text segments to prevent layout breaking characters from crashing downstream DOM models
      final String escapedContent = textContent
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');

      // Build out boilerplate scaffolding with standard typography support configurations
      final String htmlContent =
          '<!DOCTYPE html><html><head><meta charset="utf-8">'
          '<meta name="viewport" content="width=device-width, initial-scale=1.0">'
          '<style>body{white-space:pre-wrap;font-family:monospace;line-height:1.5;padding:24px;color:#222;background-color:#fff;max-width:800px;margin:0 auto;}</style>'
          '</head><body>$escapedContent</body></html>';
      onProgress?.call(0.8);

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(htmlContent, flush: true);

      onProgress?.call(1.0);
      print(
        "🎉 [TXT TO HTML] Generation of viewport web markup script complete.",
      );
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [TXT TO HTML CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 🎬 Core Pipeline: Subtitle VTT Script ➔ Stripped Reading Text Document (.txt)
  static Future<File> _executeVttToTxt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [VTT TO TXT] Extracting plain dialogue lines from WebVTT script framework...",
      );
      onProgress?.call(0.1);

      final File vttFile = File(inputPath);
      if (!await vttFile.exists())
        throw Exception(
          "Target system cannot locate source WebVTT asset layout.",
        );

      final String rawVtt = await vttFile.readAsString();
      onProgress?.call(0.3);

      final List<String> rawLines = const LineSplitter().convert(rawVtt);
      final StringBuffer transcriptBuffer = StringBuffer();
      String lastProcessedLine = "";

      // Captures full standard and shorthand formats (00:00.000 / 00:00:00.000) and line placement parameters
      final RegExp vttTimelinePattern = RegExp(
        r'^\s*(\d{2}:)?\d{2}:\d{2}\.\d{3}\s+-->\s+(\d{2}:)?\d{2}:\d{2}\.\d{3}',
      );

      for (int i = 0; i < rawLines.length; i++) {
        final String currentLine = rawLines[i].trim();

        // 1. Skip system headers, documentation metrics elements, or structural frame markers
        if (currentLine.isEmpty ||
            currentLine.startsWith('WEBVTT') ||
            currentLine.startsWith('NOTE') ||
            currentLine.startsWith('STYLE') ||
            currentLine.startsWith('REGION')) {
          continue;
        }

        // 2. Drop layout synchronization timelines
        if (vttTimelinePattern.hasMatch(currentLine)) {
          continue;
        }

        // 3. Skip standalone frame sequential counting metrics labels if injected
        if (RegExp(r'^\d+$').hasMatch(currentLine)) {
          continue;
        }

        // 4. Strip embedded stylistic tags (like <v Tim>, <b>, <i>) inside narration nodes
        final String sanitizedText = currentLine.replaceAll(
          RegExp(r'<[^>]*>'),
          '',
        );

        if (sanitizedText.isNotEmpty) {
          // Prevent adjacent duplicate sentences resulting from localized frame updates
          if (sanitizedText != lastProcessedLine) {
            transcriptBuffer.writeln(sanitizedText);
            lastProcessedLine = sanitizedText;
          }
        }

        if (i % 50 == 0 || i == rawLines.length - 1) {
          double scaleFactor = 0.3 + (0.6 * (i / rawLines.length));
          onProgress?.call(scaleFactor);
        }
      }

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(
        transcriptBuffer.toString().trim(),
        flush: true,
      );

      onProgress?.call(1.0);
      print(
        "🎉 [VTT TO TXT] Conversion of transcript file channel finalized safely.",
      );
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [VTT TO TXT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 🎬 Core Pipeline: Subtitle VTT Script ➔ Standard SRT Formatting Converter
  static Future<File> _executeVttToSrt(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [VTT TO SRT] Parsing WebVTT blocks down to sequential SRT frames...",
      );
      onProgress?.call(0.1);

      final File vttFile = File(inputPath);
      if (!await vttFile.exists())
        throw Exception(
          "Target system cannot locate source WebVTT asset configuration.",
        );

      final String vttContent = await vttFile.readAsString();
      onProgress?.call(0.3);

      final List<String> rawLines = const LineSplitter().convert(vttContent);
      final StringBuffer srtBuilder = StringBuffer();

      int srtFrameIndex = 1;
      bool insideCueBlock = false;

      // Regular expression to identify timestamp markers and isolate timing sequences safely
      // Captures full and shorthand timestamps: 00:12.050 --> 00:14.900 OR 01:00:12.050 --> 01:00:14.900
      final RegExp vttTimelinePattern = RegExp(
        r'^\s*(?:(\d{2}):)?(\d{2}):(\d{2})\.(\d{3})\s+-->\s+(?:(\d{2}):)?(\d{2}):(\d{2})\.(\d{3})',
      );

      for (int i = 0; i < rawLines.length; i++) {
        final String currentLine = rawLines[i].trim();

        // 1. Skip system descriptor tags or formatting configuration sheets
        if (currentLine.isEmpty ||
            currentLine.startsWith('WEBVTT') ||
            currentLine.startsWith('NOTE') ||
            currentLine.startsWith('STYLE') ||
            currentLine.startsWith('REGION')) {
          continue;
        }

        // 2. Identify layout timeline matches
        final RegExpMatch? timelineMatch = vttTimelinePattern.firstMatch(
          currentLine,
        );
        if (timelineMatch != null) {
          // If returning from an active sequence, inject a separation spacer line break
          if (insideCueBlock) {
            srtBuilder.writeln();
          }

          // Inject the mandatory incremental index required by the SRT format specification
          srtBuilder.writeln(srtFrameIndex.toString());
          srtFrameIndex++;

          // Parse and normalize start timestamp hours if missing
          final String startH = timelineMatch.group(1) ?? "00";
          final String startM = timelineMatch.group(2)!;
          final String startS = timelineMatch.group(3)!;
          final String startMs = timelineMatch.group(4)!;

          // Parse and normalize end timestamp hours if missing
          final String endH = timelineMatch.group(5) ?? "00";
          final String endM = timelineMatch.group(6)!;
          final String endS = timelineMatch.group(7)!;
          final String endMs = timelineMatch.group(8)!;

          // Construct the SRT timeline format using a comma radix separator
          srtBuilder.writeln(
            "$startH:$startM:$startS,$startMs --> $endH:$endM:$endS,$endMs",
          );
          insideCueBlock = true;
          continue;
        }

        // 3. Process dialogue text payload blocks
        if (insideCueBlock) {
          // Strip native inline formatting tags if they remain in the caption track
          final String cleanDialogue = currentLine.replaceAll(
            RegExp(r'<[^>]*>'),
            '',
          );
          if (cleanDialogue.isNotEmpty) {
            srtBuilder.writeln(cleanDialogue);
          }
        }

        // Handle standard processing scale tickers
        if (i % 50 == 0 || i == rawLines.length - 1) {
          double scaleFactor = 0.3 + (0.6 * (i / rawLines.length));
          onProgress?.call(scaleFactor);
        }
      }

      final File outputFile = File(outputPath);
      await outputFile.writeAsString(
        srtBuilder.toString().trim() + "\n",
        flush: true,
      );

      onProgress?.call(1.0);
      print(
        "🎉 [VTT TO SRT] Subtitle format migration successfully finalized.",
      );
      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [VTT TO SRT CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📊 Core Pipeline: Excel Workbook Grid System ➔ Flattened CSV Sheet (.csv)
  static Future<File> _executeXlsxToCsv(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print(
        "🚀 [SPREADSHEET] Opening workbook byte streams for data parsing...",
      );
      onProgress?.call(0.1);

      final File excelFile = File(inputPath);

      if (!await excelFile.exists()) {
        throw Exception(
          "Target system cannot locate source Excel asset database.",
        );
      }

      final List<int> fileBytes = await excelFile.readAsBytes();

      onProgress?.call(0.3);

      final List<int> normalizedBytes = _normalizeXlsxWorksheetTargets(
        fileBytes,
      );

      final pkg_excel.Excel excel = await pkg_excel.Excel.decodeBytesAsync(
        normalizedBytes,
      );

      onProgress?.call(0.5);

      final String targetSheetName = excel.tables.keys.first;
      final pkg_excel.Sheet? sheetTable = excel.tables[targetSheetName];

      if (sheetTable == null || sheetTable.maxRows == 0) {
        throw Exception(
          "Target spreadsheet workbook contains zero accessible active sheet rows.",
        );
      }

      final StringBuffer csvBuffer = StringBuffer();
      final int totalRowsCount = sheetTable.maxRows;

      for (int rowIndex = 0; rowIndex < totalRowsCount; rowIndex++) {
        final List<pkg_excel.Data?> rowData = sheetTable.rows[rowIndex];
        final List<String> rowCellsBuffer = [];

        for (final cell in rowData) {
          String cellValue = cell?.value?.toString() ?? "";

          if (cellValue.contains(',') ||
              cellValue.contains('"') ||
              cellValue.contains('\n') ||
              cellValue.contains('\r')) {
            cellValue = cellValue.replaceAll('"', '""');
            cellValue = '"$cellValue"';
          }

          rowCellsBuffer.add(cellValue);
        }

        csvBuffer.writeln(rowCellsBuffer.join(','));

        if (rowIndex % 20 == 0 || rowIndex == totalRowsCount - 1) {
          onProgress?.call(0.5 + (0.5 * ((rowIndex + 1) / totalRowsCount)));
        }
      }

      final File outputFile = File(outputPath);

      await outputFile.writeAsString(
        "${csvBuffer.toString().trim()}\n",
        flush: true,
      );

      onProgress?.call(1.0);

      print(
        "🎉 [XLSX TO CSV] Spreadsheet coordinates successfully flattened to plain data rows.",
      );

      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [XLSX TO CSV CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  /// 📊 Core Pipeline: Excel Workbook Grid System ➔ Document PDF Pages (.pdf)
  static Future<File> _executeXlsxToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    final String tempCsvPath = "$inputPath.temp.csv";
    try {
      print(
        "🚀 [XLSX TO PDF] Drawing physical sheet matrix frameworks to layout vectors...",
      );
      onProgress?.call(0.1);

      // Step A: Parse spreadsheet elements down to an intermediate structured CSV dataset
      await _executeXlsxToCsv(inputPath, tempCsvPath, null);
      onProgress?.call(0.5);

      // Step B: Pass dataset values to your dynamic PDF layout compiler
      final File pdfOutput = await _executeCsvToPdf(
        tempCsvPath,
        outputPath,
        null,
      );
      onProgress?.call(0.9);

      onProgress?.call(1.0);
      print(
        "🎉 [XLSX TO PDF] Transpilation process vector matrices mapped to document file streams.",
      );
      return pdfOutput;
    } catch (e, stacktrace) {
      print("🚨 [XLSX TO PDF CRASH] $e\n$stacktrace");
      rethrow;
    } finally {
      // Delete temporary file data to clean up device memory
      final File tempFile = File(tempCsvPath);
      if (await tempFile.exists()) {
        await tempFile.delete();
        print("🧹 [XLSX TO PDF CLEANUP] Local workspace cache data cleared.");
      }
    }
  }

  // =========================================================================
  // EXISTING CORE WORKERS (Retained exactly to preserve original logic)
  // =========================================================================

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
    final List<sf_pdf.TextLine> textLines = extractor.extractTextLines();
    onProgress?.call(0.8);

    if (textLines.isEmpty) {
      loadedDocument.dispose();
      onProgress?.call(1.0);
      return await File(outputPath).writeAsString('');
    }

    final StringBuffer reconstructedText = StringBuffer();
    sf_pdf.TextLine? previousLine;

    double globalMinLeft = double.infinity;
    for (final line in textLines) {
      if (line.text.trim().isNotEmpty && line.bounds.left < globalMinLeft) {
        globalMinLeft = line.bounds.left;
      }
    }
    if (globalMinLeft == double.infinity) globalMinLeft = 0;

    for (int i = 0; i < textLines.length; i++) {
      final currentLine = textLines[i];
      final String currentText = currentLine.text;

      if (currentText.trim().isEmpty) continue;

      if (previousLine != null) {
        final double currentTop = currentLine.bounds.top;
        final double previousTop = previousLine.bounds.top;
        final double previousBottom = previousLine.bounds.bottom;
        final double avgLineHeight =
            (currentLine.bounds.height + previousLine.bounds.height) / 2;

        if (currentTop < previousTop - 150) {
          reconstructedText.write('\n\n');
        } else if ((currentTop - previousTop).abs() <= 4) {
          if (!reconstructedText.toString().endsWith(' ') &&
              !currentText.startsWith(' ')) {
            reconstructedText.write(' ');
          }
        } else if (currentTop - previousBottom >= avgLineHeight * 1.3) {
          reconstructedText.write('\n\n');
        } else {
          reconstructedText.write('\n');
        }
      }

      final bool isFreshLine =
          previousLine == null ||
          (currentLine.bounds.top - previousLine.bounds.top).abs() > 4;

      if (isFreshLine) {
        final double relativeLeftOffset =
            currentLine.bounds.left - globalMinLeft;
        if (relativeLeftOffset > 12) {
          final int spaceCount = (relativeLeftOffset / 4.5).round();
          reconstructedText.write(' ' * spaceCount);
        }
      }

      reconstructedText.write(currentText);
      previousLine = textLines[i];
    }

    final File outputFile = File(outputPath);
    await outputFile.writeAsString(reconstructedText.toString());

    loadedDocument.dispose();
    onProgress?.call(1.0);
    print("🎉 [CONVERTER] Full layout restoration complete.");
    return outputFile;
  }

  static Future<File> _executeTxtToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      onProgress?.call(0.1);
      String rawText = await File(inputPath).readAsString();
      onProgress?.call(0.3);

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
      debugPrint("CRITICAL: Better Font pipeline failed: \$e\n $stacktrace");
      rethrow;
    }
  }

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
    * { -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; box-sizing: border-box !important; }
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

      final File outputFile = File(outputPath);
      await outputFile.writeAsBytes(pdfBytes);
      onProgress?.call(1.0);

      return outputFile;
    } catch (e, stacktrace) {
      print("🚨 [CONVERTER CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  static Future<File> _executeImageToPdf(
    String inputPath,
    String outputPath,
    void Function(double progress)? onProgress,
  ) async {
    try {
      print("🚀 [CONVERTER] Converting image to PDF... Source: $inputPath");
      onProgress?.call(0.1);

      final File imageFile = File(inputPath);
      final Uint8List imageBytes =
          p.extension(inputPath).toLowerCase() == '.heic'
          ? Uint8List.fromList(
              await ImageConverters.decodeHeicToPngBytes(inputPath),
            )
          : await imageFile.readAsBytes();
      onProgress?.call(0.3);

      // Decode all frames/pages.
      // For TIFF, each frame represents a separate document page.
      final img.Image? decodedImage = img.decodeImage(imageBytes);

      final PdfDocument document = PdfDocument();

      try {
        // Adds an image to a new PDF page, preserving aspect ratio.
        void appendImagePage(List<int> bitmapBytes) {
          final PdfPage page = document.pages.add();
          final PdfBitmap bitmap = PdfBitmap(bitmapBytes);

          final Size pageSize = page.getClientSize();

          final double imageWidth = bitmap.width.toDouble();
          final double imageHeight = bitmap.height.toDouble();

          double scale = 1.0;

          if (imageWidth > pageSize.width || imageHeight > pageSize.height) {
            final double widthScale = pageSize.width / imageWidth;
            final double heightScale = pageSize.height / imageHeight;

            scale = widthScale < heightScale ? widthScale : heightScale;
          }

          final double finalWidth = imageWidth * scale;
          final double finalHeight = imageHeight * scale;

          final double xOffset = (pageSize.width - finalWidth) / 2;
          final double yOffset = (pageSize.height - finalHeight) / 2;

          page.graphics.drawImage(
            bitmap,
            Rect.fromLTWH(xOffset, yOffset, finalWidth, finalHeight),
          );
        }

        if (decodedImage != null) {
          final int totalFrames = decodedImage.numFrames;

          // Each TIFF page becomes a separate PDF page.
          for (int i = 0; i < totalFrames; i++) {
            final img.Image frame = decodedImage.getFrame(i);

            // Syncfusion PdfBitmap receives normalized PNG data.
            final List<int> pngBytes = img.encodePng(frame);

            appendImagePage(pngBytes);

            onProgress?.call(0.5 + (0.35 * ((i + 1) / totalFrames)));
          }
        } else {
          // Preserve the previous fallback for formats the image
          // package cannot decode but Syncfusion might support.
          appendImagePage(imageBytes);
          onProgress?.call(0.85);
        }

        final List<int> pdfBytes = await document.save();

        final File outputFile = File(outputPath);

        await outputFile.writeAsBytes(pdfBytes, flush: true);

        onProgress?.call(1.0);

        print("🎉 [CONVERTER] Image successfully converted into PDF!");

        return outputFile;
      } finally {
        document.dispose();
      }
    } catch (e, stacktrace) {
      print("🚨 [IMAGE TO PDF CRASH] $e\n$stacktrace");
      rethrow;
    }
  }

  static List<int> _normalizeXlsxWorksheetTargets(List<int> originalBytes) {
    final Archive sourceArchive = ZipDecoder().decodeBytes(originalBytes);
    final Archive normalizedArchive = Archive();

    bool foundWorkbookRels = false;

    for (final ArchiveFile entry in sourceArchive) {
      if (!entry.isFile) continue;

      List<int> content = List<int>.from(entry.content);

      if (entry.name == 'xl/_rels/workbook.xml.rels') {
        foundWorkbookRels = true;

        final String xml = utf8.decode(content);

        // Remove the leading /xl/ from absolute worksheet targets.
        final String normalizedXml = xml.replaceAllMapped(
          RegExp(
            r"""(<Relationship\b[^>]*\bTarget\s*=\s*["'])/xl/([^"']+)(["'])""",
          ),
          (match) => '${match[1]}${match[2]}${match[3]}',
        );

        content = utf8.encode(normalizedXml);
      }

      normalizedArchive.addFile(
        ArchiveFile(entry.name, content.length, content),
      );
    }

    if (!foundWorkbookRels) {
      throw Exception('Invalid XLSX: Missing workbook relationships file.');
    }

    final List<int>? normalizedBytes = ZipEncoder().encode(normalizedArchive);

    if (normalizedBytes == null) {
      throw Exception('Failed to normalize XLSX workbook.');
    }

    return normalizedBytes;
  }

  static Future<String> _recognizeImageText(String inputPath) async {
    Directory? tempDirectory;
    TextRecognizer? textRecognizer;

    try {
      final extension = p.extension(inputPath).toLowerCase();
      final imagePaths = <String>[];

      // TIFF needs to be rasterized before being passed to ML Kit.
      if (extension == '.tif' || extension == '.tiff') {
        final imageBytes = await File(inputPath).readAsBytes();
        final decodedImage = img.decodeImage(imageBytes);

        if (decodedImage == null) {
          throw Exception("Couldn't decode the TIFF image for OCR.");
        }

        tempDirectory = await Directory.systemTemp.createTemp('velocity_ocr_');

        // Process every TIFF page/frame, not just the first one.
        for (int i = 0; i < decodedImage.numFrames; i++) {
          final frame = decodedImage.getFrame(i);
          final pngBytes = img.encodePng(frame);

          final pngPath = p.join(tempDirectory.path, 'page_$i.png');

          await File(pngPath).writeAsBytes(pngBytes, flush: true);

          imagePaths.add(pngPath);
        }
      } else {
        // Existing PNG/JPG/etc. inputs can continue using their original path.
        imagePaths.add(inputPath);
      }

      textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

      final extractedPages = <String>[];

      for (final imagePath in imagePaths) {
        final inputImage = InputImage.fromFilePath(imagePath);

        final recognizedText = await textRecognizer.processImage(inputImage);

        final pageText = recognizedText.text.trim();

        if (pageText.isNotEmpty) {
          extractedPages.add(pageText);
        }
      }

      final extractedText = extractedPages.join('\n\n').trim();

      if (extractedText.isEmpty) {
        throw Exception("OCR couldn't detect readable text in this image.");
      }

      return extractedText;
    } finally {
      // Always release the native recognizer.
      await textRecognizer?.close();

      // Always clean up temporary TIFF page images.
      if (tempDirectory != null && await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
    }
  }
}
