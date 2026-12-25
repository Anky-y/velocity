import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel_plus/excel_plus.dart' as excel;
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

import 'package:velocity/data/format_registry.dart';

class QaFixture {
  final File? file;
  final String? skipReason;

  const QaFixture.available(this.file) : skipReason = null;
  const QaFixture.skipped(this.skipReason) : file = null;

  bool get isAvailable => file != null;
}

/// Shared fixture generation and output validation for the on-device QA suites.
class VelocityQaSupport {
  static const String textSentinel = 'VELOCITY_QA_SENTINEL';

  static Future<QaFixture> createFixture(String extension, Directory directory) async {
    final ext = extension.toLowerCase();
    try {
      final category = FormatRegistry.extensionToCategory[ext];
      if (category == 'image') {
        return QaFixture.available(await _createImageFixture(ext, directory));
      }
      if (category == 'video') {
        return QaFixture.available(await _createVideoFixture(ext, directory));
      }
      if (category == 'audio') {
        return QaFixture.available(await _createAudioFixture(ext, directory));
      }
      if (category == 'document') {
        return QaFixture.available(await _createDocumentFixture(ext, directory));
      }
      return QaFixture.skipped('No fixture generator exists for .$ext.');
    } catch (error) {
      return QaFixture.skipped(
        'Could not create a valid .$ext input fixture on this device: $error',
      );
    }
  }

  static Future<File> _createImageFixture(String extension, Directory directory) async {
    final image = img.Image(width: 640, height: 220);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));
    img.drawString(
      image,
      'VELOCITY QA 123',
      font: img.arial48,
      x: 24,
      y: 76,
      color: img.ColorRgb8(20, 20, 20),
    );

    final output = File('${directory.path}/source_image.$extension');
    switch (extension) {
      case 'png':
        await output.writeAsBytes(img.encodePng(image));
        break;
      case 'jpg':
      case 'jpeg':
        await output.writeAsBytes(img.encodeJpg(image, quality: 95));
        break;
      case 'gif':
        await output.writeAsBytes(img.GifEncoder().encode(image));
        break;
      case 'bmp':
        await output.writeAsBytes(img.BmpEncoder().encode(image));
        break;
      case 'ico':
        await output.writeAsBytes(img.encodeIco(image));
        break;
      case 'webp':
      case 'heic':
        final basePng = File('${directory.path}/source_image_base.png');
        await basePng.writeAsBytes(img.encodePng(image));
        final format = extension == 'webp' ? CompressFormat.webp : CompressFormat.heic;
        final encoded = await FlutterImageCompress.compressAndGetFile(
          basePng.path,
          output.path,
          quality: 95,
          format: format,
        );
        if (encoded == null || !await File(encoded.path).exists()) {
          throw StateError('Native $extension fixture encoder returned no file.');
        }
        break;
      case 'tiff':
      case 'tif':
        final basePng = File('${directory.path}/source_image_base.png');
        await basePng.writeAsBytes(img.encodePng(image));
        await _runFfmpeg(
          '-y -i "${basePng.path}" -frames:v 1 "${output.path}"',
          output,
        );
        break;
      default:
        throw UnsupportedError('No image fixture generator for .$extension.');
    }
    return output;
  }

  static Future<File> _createVideoFixture(String extension, Directory directory) async {
    final output = File('${directory.path}/source_video.$extension');
    final codecs = extension == 'webm'
        ? '-c:v libvpx -c:a libvorbis'
        : extension == 'avi'
            ? '-c:v mpeg4 -c:a libmp3lame'
            : '-c:v libx264 -c:a aac';

    await _runFfmpeg(
      '-y '
      '-f lavfi -i "testsrc2=size=320x240:rate=15:duration=2" '
      '-f lavfi -i "sine=frequency=440:sample_rate=44100:duration=2" '
      '-shortest -pix_fmt yuv420p $codecs "${output.path}"',
      output,
    );
    return output;
  }

  static Future<File> _createAudioFixture(String extension, Directory directory) async {
    final output = File('${directory.path}/source_audio.$extension');
    final codec = switch (extension) {
      'mp3' => '-c:a libmp3lame -b:a 128k',
      'm4a' => '-c:a aac -b:a 128k',
      'flac' => '-c:a flac',
      'ogg' => '-c:a libvorbis -q:a 4',
      'wav' => '-c:a pcm_s16le',
      _ => throw UnsupportedError('No audio fixture generator for .$extension.'),
    };

    await _runFfmpeg(
      '-y -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=3" '
      '$codec "${output.path}"',
      output,
    );
    return output;
  }

  static Future<File> _createDocumentFixture(String extension, Directory directory) async {
    final output = File('${directory.path}/source_document.$extension');
    switch (extension) {
      case 'txt':
        await output.writeAsString(
          '$textSentinel\nA second line with punctuation: commas, "quotes", and symbols.',
        );
        break;
      case 'html':
        await output.writeAsString(
          '<!doctype html><html><head><meta charset="utf-8">'
          '<title>Velocity QA</title></head><body>'
          '<h1>$textSentinel</h1><p>HTML conversion fixture.</p>'
          '</body></html>',
        );
        break;
      case 'md':
      case 'mkd':
        await output.writeAsString(
          '# $textSentinel\n\nA Markdown paragraph with **bold** text and a [link](https://example.com).',
        );
        break;
      case 'csv':
        await output.writeAsString(
          'Name,Description,Reference\n'
          'Velocity,"A converter, compressor and PDF toolkit",$textSentinel\n'
          'Second row,"Contains a comma, too",42\n',
        );
        break;
      case 'srt':
        await output.writeAsString(
          '1\n00:00:00,000 --> 00:00:01,500\n$textSentinel\n\n'
          '2\n00:00:01,500 --> 00:00:03,000\nSecond subtitle line\n',
        );
        break;
      case 'vtt':
        await output.writeAsString(
          'WEBVTT\n\n'
          '00:00:00.000 --> 00:00:01.500\n$textSentinel\n\n'
          '00:00:01.500 --> 00:00:03.000\nSecond subtitle line\n',
        );
        break;
      case 'pdf':
        final document = pdf.PdfDocument();
        document.pages.add().graphics.drawString(
          textSentinel,
          pdf.PdfStandardFont(pdf.PdfFontFamily.helvetica, 18),
        );
        await output.writeAsBytes(await document.save());
        document.dispose();
        break;
      case 'docx':
        final archive = Archive();
        _addZipText(archive, '[Content_Types].xml',
          '<?xml version="1.0" encoding="UTF-8"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '</Types>');
        _addZipText(archive, '_rels/.rels',
          '<?xml version="1.0" encoding="UTF-8"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
          '</Relationships>');
        _addZipText(archive, 'word/document.xml',
          '<?xml version="1.0" encoding="UTF-8"?>'
          '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:body><w:p><w:r><w:t>$textSentinel</w:t></w:r></w:p>'
          '<w:p><w:r><w:t>Second DOCX paragraph.</w:t></w:r></w:p>'
          '</w:body></w:document>');
        final bytes = ZipEncoder().encode(archive);
        if (bytes == null) throw StateError('Could not encode DOCX fixture.');
        await output.writeAsBytes(bytes);
        break;
      case 'xlsx':
        final workbook = xlsio.Workbook();
        final sheet = workbook.worksheets[0];
        sheet.getRangeByName('A1').setText('Name');
        sheet.getRangeByName('B1').setText('Reference');
        sheet.getRangeByName('A2').setText(textSentinel);
        sheet.getRangeByName('B2').setNumber(42);
        final bytes = workbook.saveAsStream();
        workbook.dispose();
        await output.writeAsBytes(bytes);
        break;
      default:
        throw UnsupportedError('No document fixture generator for .$extension.');
    }
    return output;
  }

  static void _addZipText(Archive archive, String name, String value) {
    final bytes = utf8.encode(value);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  static Future<void> _runFfmpeg(String command, File output) async {
    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();
    if (!ReturnCode.isSuccess(returnCode)) {
      final logs = await session.getAllLogsAsString();
      throw StateError('FFmpeg fixture generation failed: $logs');
    }
    if (!await output.exists() || await output.length() == 0) {
      throw StateError('FFmpeg reported success but produced no fixture.');
    }
  }

  static Future<void> validateOutput(
    File output,
    String extension, {
    String? expectedText,
  }) async {
    if (!await output.exists()) throw StateError('Output file does not exist: ${output.path}');
    if (await output.length() <= 0) throw StateError('Output file is empty: ${output.path}');

    final ext = extension.toLowerCase();
    final category = FormatRegistry.extensionToCategory[ext];
    if (category == 'image') {
      await _validateImage(output, ext);
    } else if (category == 'video' || category == 'audio') {
      await _validateMedia(output, ext, category!);
    } else {
      await _validateDocument(output, ext);
    }

    if (expectedText != null) {
      final extracted = await _extractText(output, ext);
      if (!extracted.toLowerCase().contains(expectedText.toLowerCase())) {
        final preview = extracted.substring(0, extracted.length < 240 ? extracted.length : 240);
        throw StateError(
          'Output did not preserve expected text "$expectedText". Extracted content: $preview',
        );
      }
    }
  }

  static Future<void> _validateImage(File file, String extension) async {
    final bytes = await file.readAsBytes();
    if (!_hasExpectedImageSignature(bytes, extension)) {
      throw StateError('File extension .$extension does not match its binary image signature.');
    }

    if (extension == 'heic') {
      final session = await FFprobeKit.getMediaInformation(file.path);
      final information = session.getMediaInformation();
      if (information == null || (information.getStreams()?.isEmpty ?? true)) {
        throw StateError('FFprobe could not read the HEIC image.');
      }
      return;
    }

    final decoded = img.decodeImage(Uint8List.fromList(bytes));
    if (decoded == null) throw StateError('Image decoder could not open the .$extension output.');
    if (decoded.width <= 0 || decoded.height <= 0) throw StateError('Image output has invalid dimensions.');
  }

  static bool _hasExpectedImageSignature(List<int> bytes, String extension) {
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff;
      case 'png':
        return bytes.length >= 8 &&
            const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]
                .asMap().entries.every((entry) => bytes[entry.key] == entry.value);
      case 'gif':
        return bytes.length >= 6 &&
            (ascii.decode(bytes.take(6)) == 'GIF87a' || ascii.decode(bytes.take(6)) == 'GIF89a');
      case 'bmp':
        return bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4d;
      case 'ico':
        return bytes.length >= 4 && bytes[0] == 0 && bytes[1] == 0 && bytes[2] == 1 && bytes[3] == 0;
      case 'webp':
        return bytes.length >= 12 &&
            ascii.decode(bytes.sublist(0, 4)) == 'RIFF' &&
            ascii.decode(bytes.sublist(8, 12)) == 'WEBP';
      case 'tif':
      case 'tiff':
        return bytes.length >= 4 &&
            ((bytes[0] == 0x49 && bytes[1] == 0x49 && bytes[2] == 0x2a && bytes[3] == 0) ||
             (bytes[0] == 0x4d && bytes[1] == 0x4d && bytes[2] == 0 && bytes[3] == 0x2a));
      case 'heic':
        return bytes.length >= 12 &&
            ascii.decode(bytes.sublist(4, 8)) == 'ftyp' &&
            ['heic', 'heix', 'mif1'].contains(ascii.decode(bytes.sublist(8, 12)));
      default:
        return false;
    }
  }

  static Future<void> _validateMedia(File file, String extension, String category) async {
    final session = await FFprobeKit.getMediaInformation(file.path);
    final information = session.getMediaInformation();
    if (information == null) throw StateError('FFprobe could not read the .$extension output.');

    final streams = information.getStreams() ?? [];
    final expectedStreamType = category == 'video' ? 'video' : 'audio';
    if (!streams.any((stream) => stream.getType() == expectedStreamType)) {
      throw StateError('Output does not contain the expected $expectedStreamType stream.');
    }

    final format = (information.getFormat() ?? '').toLowerCase();
    final expectedFormats = <String, List<String>>{
      'mp4': ['mp4', 'mov'], 'mov': ['mov', 'mp4'], 'webm': ['webm'],
      'avi': ['avi'], 'mkv': ['matroska'], 'mp3': ['mp3'], 'wav': ['wav'],
      'm4a': ['m4a', 'mov', 'mp4'], 'flac': ['flac'], 'ogg': ['ogg'],
    };
    final hints = expectedFormats[extension] ?? [extension];
    if (!hints.any(format.contains)) {
      throw StateError('Expected .$extension container, but FFprobe detected "$format".');
    }

    final duration = double.tryParse(information.getDuration() ?? '');
    if (duration == null || duration <= 0) throw StateError('Media output has no valid duration.');
  }

  static Future<void> _validateDocument(File file, String extension) async {
    final bytes = await file.readAsBytes();
    switch (extension) {
      case 'pdf':
        final document = pdf.PdfDocument(inputBytes: bytes);
        try {
          if (document.pages.count <= 0) throw StateError('PDF output contains no pages.');
        } finally {
          document.dispose();
        }
        break;
      case 'docx':
        final archive = ZipDecoder().decodeBytes(bytes);
        if (!archive.files.any((entry) => entry.isFile && entry.name == 'word/document.xml')) {
          throw StateError('DOCX output is missing word/document.xml.');
        }
        break;
      case 'xlsx':
        final archive = ZipDecoder().decodeBytes(bytes);
        if (!archive.files.any((entry) => entry.isFile && entry.name == 'xl/workbook.xml')) {
          throw StateError('XLSX output is missing xl/workbook.xml.');
        }
        break;
      case 'html':
        final content = utf8.decode(bytes).toLowerCase();
        if (!content.contains('<html') || !content.contains('</html>')) {
          throw StateError('HTML output does not contain a complete HTML document.');
        }
        break;
      case 'txt':
      case 'csv':
      case 'srt':
      case 'vtt':
        final content = utf8.decode(bytes);
        if (content.trim().isEmpty) throw StateError('.$extension output contains no readable text.');
        if (extension == 'srt' &&
            !RegExp(r'\d{2}:\d{2}:\d{2}[,.]\d{3}\s+-->').hasMatch(content)) {
          throw StateError('SRT output contains no valid cue timestamps.');
        }
        if (extension == 'vtt' &&
            (!content.trimLeft().startsWith('WEBVTT') ||
             !RegExp(r'\d{2}:\d{2}:\d{2}\.\d{3}\s+-->').hasMatch(content))) {
          throw StateError('VTT output is missing its header or cue timestamps.');
        }
        break;
      default:
        throw UnsupportedError('No output validator exists for .$extension.');
    }
  }

  static Future<String> _extractText(File file, String extension) async {
    switch (extension) {
      case 'txt':
      case 'csv':
      case 'srt':
      case 'vtt':
        return utf8.decode(await file.readAsBytes());
      case 'html':
        final html = utf8.decode(await file.readAsBytes());
        return html.replaceAll(RegExp(r'<[^>]*>'), ' ')
            .replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&')
            .replaceAll('&lt;', '<').replaceAll('&gt;', ' ');
      case 'pdf':
        final document = pdf.PdfDocument(inputBytes: await file.readAsBytes());
        try {
          return pdf.PdfTextExtractor(document).extractTextLines()
              .map((line) => line.text).join(' ');
        } finally {
          document.dispose();
        }
      case 'docx':
        final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
        final parts = archive.files.where((entry) => entry.isFile && entry.name == 'word/document.xml');
        if (parts.isEmpty) return '';
        return _decodeXmlText(utf8.decode(List<int>.from(parts.first.content as List)));
      case 'xlsx':
        final workbook = await excel.Excel.decodeBytesAsync(await file.readAsBytes());
        final buffer = StringBuffer();
        for (final sheet in workbook.tables.values) {
          for (final row in sheet.rows) {
            for (final cell in row) {
              buffer.write('${cell?.value ?? ''} ');
            }
          }
        }
        return buffer.toString();
      default:
        return '';
    }
  }

  static String _decodeXmlText(String xml) {
    return xml.replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&amp;', '&').replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>').replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  static String? expectedTextForConversion(String sourceExtension, String targetExtension) {
    final sourceCategory = FormatRegistry.extensionToCategory[sourceExtension];
    if (sourceCategory == 'image') {
      return targetExtension == 'txt' || targetExtension == 'docx' ? 'VELOCITY' : null;
    }
    if (sourceCategory == 'document') return textSentinel;
    return null;
  }
}
