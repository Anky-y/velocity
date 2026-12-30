// import 'dart:io';
// import 'dart:convert';
// import 'package:flutter_test/flutter_test.dart';
// import 'package:path/path.dart' as p;
// import 'package:path_provider/path_provider.dart';
// import 'package:image/image.dart' as img;
// import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
// import 'package:ffmpeg_kit_flutter_new/return_code.dart';
// import 'dart:typed_data';

// import 'package:velocity/data/conversion_format_registry.dart';
// import 'package:velocity/services/conversion/conversion_manager.dart';
// import 'package:velocity/services/compression/compression_manager.dart';

// import 'package:syncfusion_flutter_pdf/pdf.dart' as sf_pdf;
// import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;
// import 'package:archive/archive.dart';

// void main() {
//   LiveTestWidgetsFlutterBinding.ensureInitialized();

//   group('Velocity Universal Hardware Matrix Benchmarks', () {
//     late Directory tempDir;

//     setUpAll(() async {
//       tempDir = await getTemporaryDirectory();
//     });

//     for (String sourceExt in FormatRegistry.conversionRules.keys) {
//       test('Matrix Validation Pipeline: [ $sourceExt ]', () async {
//         final category =
//             FormatRegistry.extensionToCategory[sourceExt.toLowerCase()] ??
//             'Image';
//         final sourcePath = p.join(tempDir.path, 'bench_source.$sourceExt');
//         final sourceFile = File(sourcePath);

//         // =========================================================
//         // 1. AUTOMATED VALID ASSET CREATION PIPELINE
//         // =========================================================
//         if (category == 'Image') {
//           final dummyImg = img.Image(width: 64, height: 64)
//             ..clear(img.ColorRgb8(0, 0, 255));
//           Uint8List bytes;
//           if (sourceExt == 'png')
//             bytes = Uint8List.fromList(img.PngEncoder().encode(dummyImg));
//           else if (sourceExt == 'gif')
//             bytes = Uint8List.fromList(img.GifEncoder().encode(dummyImg));
//           else if (sourceExt == 'bmp')
//             bytes = Uint8List.fromList(img.BmpEncoder().encode(dummyImg));
//           else if (sourceExt == 'ico')
//             bytes = Uint8List.fromList(img.encodeIco(dummyImg));
//           else
//             bytes = Uint8List.fromList(img.JpegEncoder().encode(dummyImg));
//           await sourceFile.writeAsBytes(bytes);
//         } else if (category == 'Audio') {
//           final genCommand =
//               '-f lavfi -i sine=duration=1:frequency=440 "$sourcePath" -y';
//           final session = await FFmpegKit.execute(genCommand);
//           expect(
//             ReturnCode.isSuccess(await session.getReturnCode()),
//             true,
//             reason: 'Failed Audio Synth',
//           );
//         } else if (category == 'Video') {
//           String vCodec = sourceExt == 'webm' ? 'libvpx' : 'libx264';
//           String aCodec = sourceExt == 'webm' ? 'libvorbis' : 'aac';
//           final genCommand =
//               '-f lavfi -i testsrc=duration=1:size=160x120:rate=10 -f lavfi -i sine=duration=1:frequency=440 -c:v $vCodec -pix_fmt yuv420p -c:a $aCodec -shortest "$sourcePath" -y';
//           final session = await FFmpegKit.execute(genCommand);
//           expect(
//             ReturnCode.isSuccess(await session.getReturnCode()),
//             true,
//             reason: 'Failed Video Synth',
//           );
//         } else if (category == 'document') {
//           if (sourceExt == 'txt')
//             await sourceFile.writeAsString("Velocity Matrix Test Data.");
//           else if (sourceExt == 'html')
//             await sourceFile.writeAsString(
//               "<html><body><p>Velocity Output</p></body></html>",
//             );
//           else if (sourceExt == 'md' || sourceExt == 'mkd')
//             await sourceFile.writeAsString("# Velocity\n\nMatrix Benchmark");
//           else if (sourceExt == 'csv')
//             await sourceFile.writeAsString("Header1,Header2\nData1,Data2");
//           else if (sourceExt == 'srt')
//             await sourceFile.writeAsString(
//               "1\n00:00:01,000 --> 00:00:02,000\nVelocity Test",
//             );
//           else if (sourceExt == 'vtt')
//             await sourceFile.writeAsString(
//               "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nVelocity Test",
//             );
//           else if (sourceExt == 'pdf') {
//             final doc = sf_pdf.PdfDocument();
//             doc.pages.add().graphics.drawString(
//               "Velocity Analytics",
//               sf_pdf.PdfStandardFont(sf_pdf.PdfFontFamily.helvetica, 12),
//             );
//             await sourceFile.writeAsBytes(await doc.save());
//             doc.dispose();
//           } else if (sourceExt == 'xlsx') {
//             // Replaced conflicting Excel logic completely with modern XlsIO
//             final xlsio.Workbook workbook = xlsio.Workbook();
//             final xlsio.Worksheet sheet = workbook.worksheets[0];
//             sheet.getRangeByName('A1').setText("Velocity Matrix Test Data");
//             final List<int> excelBytes = workbook.saveAsStream();
//             workbook.dispose();
//             await sourceFile.writeAsBytes(Uint8List.fromList(excelBytes));
//           } else if (sourceExt == 'docx') {
//             final archive = Archive();
//             final contentTypes = utf8.encode(
//               '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
//             );
//             final rels = utf8.encode(
//               '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
//             );
//             final doc = utf8.encode(
//               '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>Velocity Analytics</w:t></w:r></w:p></w:body></w:document>',
//             );
//             archive.addFile(
//               ArchiveFile(
//                 '[Content_Types].xml',
//                 contentTypes.length,
//                 contentTypes,
//               ),
//             );
//             archive.addFile(ArchiveFile('_rels/.rels', rels.length, rels));
//             archive.addFile(ArchiveFile('word/document.xml', doc.length, doc));
//             await sourceFile.writeAsBytes(ZipEncoder().encode(archive)!);
//           }
//         }

//         final int sourceSize = sourceFile.lengthSync();
//         print(
//           '\n--- 🧪 TESTING PIPELINES FOR [ $sourceExt ] ($sourceSize bytes) ---',
//         );

//         // =========================================================
//         // 2. COMPRESSION MATRIX TESTING
//         // =========================================================
//         final compressStopwatch = Stopwatch()..start();
//         final compressedFile = await CompressionManager.execute(
//           filePath: sourceFile.path,
//           extension: sourceExt,
//           onProgress: (_) {},
//           imageQuality: 50,
//           imageResize: 'Medium',
//           videoQuality: 28,
//           videoResolution: '720p',
//           videoFrameRate: '30 FPS',
//           videoAudioQuality: '128 kbps',
//           audioBitrate: '64 kbps',
//           audioSampleRate: '44.1kHz',
//           audioChannels: 'Mono',
//           pdfImageQuality: 50,
//           pdfDownscaleDpi: '150 DPI',
//           pdfRemoveMetadata: true,
//         );
//         compressStopwatch.stop();

//         expect(
//           compressedFile.existsSync(),
//           true,
//           reason: 'Compression failed for $sourceExt',
//         );
//         final double compMs = compressStopwatch.elapsedMicroseconds / 1000.0;
//         print(
//           '🗜️ [COMPRESSED] ${sourceExt.toUpperCase()} | Time: ${compMs.toStringAsFixed(2)}ms | Size: ${compressedFile.lengthSync()} B',
//         );

//         // =========================================================
//         // 3. CONVERSION MATRIX TESTING
//         // =========================================================
//         final targets = FormatRegistry.getAvailableTargets(sourceExt);
//         for (String targetExt in targets) {
//           if (targetExt.toLowerCase() == 'webp')
//             continue; // Skip webp on local native tests

//           final convStopwatch = Stopwatch()..start();
//           final convertedFile = await ConversionManager.execute(
//             filePath: sourceFile.path,
//             fromExtension: sourceExt,
//             targetExtension: targetExt,
//             fileType: category.toLowerCase(),
//             onProgress: (_) {},
//           );
//           convStopwatch.stop();

//           final int targetSize = convertedFile.lengthSync();
//           final double durationMs = convStopwatch.elapsedMicroseconds / 1000.0;

//           expect(
//             convertedFile.existsSync(),
//             true,
//             reason: 'Failed outputting $sourceExt ➔ $targetExt',
//           );
//           expect(targetSize, greaterThan(0));

//           print(
//             '🎬 [CONVERTED]  ${sourceExt.toUpperCase()} ➔ ${targetExt.toUpperCase()} | Time: ${durationMs.toStringAsFixed(2)}ms | Size: $targetSize B',
//           );
//         }
//       });
//     }
//   });
// }
