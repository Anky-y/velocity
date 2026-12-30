// import 'dart:io';
// import 'dart:convert';
// import 'dart:typed_data';
// import 'package:flutter/material.dart';
// import 'package:flutter/services.dart';
// import 'package:path/path.dart' as p;
// import 'package:path_provider/path_provider.dart';
// import 'package:image/image.dart' as img;
// import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';

// import 'package:velocity/data/conversion_format_registry.dart';
// import 'package:velocity/services/conversion/conversion_manager.dart';
// import 'package:velocity/services/compression/compression_manager.dart';

// import 'package:syncfusion_flutter_pdf/pdf.dart' as sf_pdf;
// import 'package:excel_plus/excel_plus.dart' as pkg_excel;
// import 'package:archive/archive.dart';

// class TestUiRunnerApp extends StatefulWidget {
//   const TestUiRunnerApp({super.key});

//   @override
//   State<TestUiRunnerApp> createState() => _TestUiRunnerAppState();
// }

// class _TestUiRunnerAppState extends State<TestUiRunnerApp> {
//   final List<String> _logs = [];
//   bool _isRunning = false;
//   String _outputPathMessage = '';

//   void _runMatrixAnalytics() async {
//     setState(() {
//       _isRunning = true;
//       _logs.clear();
//       _outputPathMessage = '';
//       _logs.add('🚀 Initializing Public Media Hardware Matrix...');
//     });
//     await Future.delayed(Duration.zero);

//     // 1. Point to the public user-accessible directory
//     final testFolder = Directory(
//       '/storage/emulated/0/Documents/Velocity_Outputs',
//     );

//     try {
//       if (!testFolder.existsSync()) {
//         testFolder.createSync(recursive: true);
//       }
//       setState(() {
//         _outputPathMessage = '📁 Public Output Directory:\n${testFolder.path}';
//       });
//       await Future.delayed(Duration.zero);
//     } catch (e) {
//       setState(() {
//         _isRunning = false;
//         _logs.add(
//           '❌ [STORAGE ERROR] Permissions missing or directory creation failed: $e',
//         );
//       });
//       return;
//     }

//     for (String sourceExt in FormatRegistry.conversionRules.keys) {
//       // FIX: Force extension to lowercase and trim hidden spaces to prevent generation block skipping
//       final cleanSrc = sourceExt.toLowerCase().trim();
//       final category = FormatRegistry.extensionToCategory[cleanSrc] ?? 'Image';
//       final sourcePath = p.join(
//         testFolder.path,
//         '00_SOURCE_ORIGINAL.$cleanSrc',
//       );
//       final sourceFile = File(sourcePath);

//       setState(() {
//         _logs.add('\n📦 SYNCING BASE ASSET: ${sourceExt.toUpperCase()}...');
//       });
//       await Future.delayed(Duration.zero);

//       // =========================================================
//       // GENERATE VALID ASSET DATA
//       // =========================================================
//       try {
//         if (category == 'Image') {
//           final dummyImg = img.Image(width: 128, height: 128);
//           img.fill(dummyImg, color: img.ColorRgb8(33, 150, 243));
//           Uint8List sourceBytes;
//           if (cleanSrc == 'png')
//             sourceBytes = Uint8List.fromList(img.PngEncoder().encode(dummyImg));
//           else if (cleanSrc == 'gif')
//             sourceBytes = Uint8List.fromList(img.GifEncoder().encode(dummyImg));
//           else if (cleanSrc == 'bmp')
//             sourceBytes = Uint8List.fromList(img.BmpEncoder().encode(dummyImg));
//           else if (cleanSrc == 'ico')
//             sourceBytes = Uint8List.fromList(img.encodeIco(dummyImg));
//           else
//             sourceBytes = Uint8List.fromList(
//               img.JpegEncoder().encode(dummyImg),
//             );

//           // FIX: Ensure file writing is strictly awaited before continuing
//           await sourceFile.writeAsBytes(sourceBytes);
//         } else if (category == 'Audio') {
//           final genCommand =
//               '-f lavfi -i sine=duration=1:frequency=440 "$sourcePath" -y';
//           await FFmpegKit.execute(genCommand);
//         } else if (category == 'Video') {
//           String vCodec = cleanSrc == 'webm' ? 'libvpx' : 'libx264';
//           String aCodec = cleanSrc == 'webm' ? 'libvorbis' : 'aac';
//           final genCommand =
//               '-f lavfi -i testsrc=duration=1:size=160x120:rate=10 -f lavfi -i sine=duration=1:frequency=440 -c:v $vCodec -pix_fmt yuv420p -c:a $aCodec -shortest "$sourcePath" -y';
//           await FFmpegKit.execute(genCommand);
//         } else if (category == 'document') {
//           if (cleanSrc == 'txt')
//             await sourceFile.writeAsString("Velocity Matrix Test Data.");
//           else if (cleanSrc == 'html')
//             await sourceFile.writeAsString(
//               "<html><body><p>Velocity Output</p></body></html>",
//             );
//           else if (cleanSrc == 'md' || cleanSrc == 'mkd')
//             await sourceFile.writeAsString("# Velocity\n\nMatrix Benchmark");
//           else if (cleanSrc == 'csv')
//             await sourceFile.writeAsString("Header1,Header2\nData1,Data2");
//           else if (cleanSrc == 'srt')
//             await sourceFile.writeAsString(
//               "1\n00:00:01,000 --> 00:00:02,000\nVelocity Test",
//             );
//           else if (cleanSrc == 'vtt')
//             await sourceFile.writeAsString(
//               "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nVelocity Test",
//             );
//           else if (cleanSrc == 'pdf') {
//             final doc = sf_pdf.PdfDocument();
//             doc.pages.add().graphics.drawString(
//               "Velocity Analytics",
//               sf_pdf.PdfStandardFont(sf_pdf.PdfFontFamily.helvetica, 12),
//             );
//             await sourceFile.writeAsBytes(await doc.save());
//             doc.dispose();
//           } else if (cleanSrc == 'xlsx') {
//             final ex = pkg_excel.Excel.createExcel();
//             await sourceFile.writeAsBytes(ex.encode()!);
//           } else if (cleanSrc == 'docx') {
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

//         // FIX: Verify file physical existence explicitly before triggering length checks
//         if (!sourceFile.existsSync()) {
//           throw PathNotFoundException(
//             sourcePath,
//             const OSError(),
//             'File asset creation did not complete successfully.',
//           );
//         }
//       } catch (e) {
//         setState(() {
//           _logs.add('❌ [GENERATION FAIL] ${sourceExt.toUpperCase()} | $e');
//         });
//         await Future.delayed(const Duration(milliseconds: 50));
//         continue; // Prevent downstream crash, skip to the next format rules
//       }

//       final int sourceSize = sourceFile.lengthSync();

//       // =========================================================
//       // RUN COMPRESSION TEST ON SOURCE
//       // =========================================================
//       setState(
//         () =>
//             _logs.add('🗜️ Compressing original ${sourceExt.toUpperCase()}...'),
//       );
//       await Future.delayed(Duration.zero);

//       try {
//         final compWatch = Stopwatch()..start();
//         final tempCompFile = await CompressionManager.execute(
//           filePath: sourceFile.path,
//           extension: cleanSrc,
//           onProgress: (_) {},
//           imageQuality: 30,
//           imageResize: 'Medium',
//           videoQuality: 28,
//           videoResolution: '720p',
//           videoFrameRate: '30 FPS',
//           videoAudioQuality: '64 kbps',
//           audioBitrate: '64 kbps',
//           audioSampleRate: '44.1kHz',
//           audioChannels: 'Mono',
//           pdfImageQuality: 40,
//           pdfDownscaleDpi: '150 DPI',
//           pdfRemoveMetadata: true,
//         );

//         final pubComp = await tempCompFile.copy(
//           p.join(testFolder.path, 'COMPRESSED_00_SOURCE.$cleanSrc'),
//         );
//         compWatch.stop();

//         final int compSize = pubComp.lengthSync();
//         final double compSavings = (1.0 - (compSize / sourceSize)) * 100;
//         final String sign = compSavings >= 0 ? '+' : '';

//         setState(() {
//           _logs.removeLast();
//           _logs.add(
//             '🗜️ [COMPRESSED] ${sourceExt.toUpperCase()} | ⏱️ ${compWatch.elapsedMilliseconds}ms | 📉 $sign${compSavings.toStringAsFixed(1)}%',
//           );
//         });
//       } catch (e) {
//         setState(() {
//           _logs.removeLast();
//           _logs.add('❌ [COMPRESS FAIL] ${sourceExt.toUpperCase()} | $e');
//         });
//       }
//       await Future.delayed(Duration.zero);

//       // =========================================================
//       // RUN CONVERSION MATRIX TESTS
//       // =========================================================
//       final targets = FormatRegistry.getAvailableTargets(cleanSrc);
//       for (String targetExt in targets) {
//         if (targetExt.toLowerCase() == 'webp') continue;

//         setState(() {
//           _logs.add(
//             '⏳ Converting: ${sourceExt.toUpperCase()} ➔ ${targetExt.toUpperCase()}...',
//           );
//         });
//         await Future.delayed(Duration.zero);

//         final stopwatch = Stopwatch()..start();
//         try {
//           final File tempConvertedFile = await ConversionManager.execute(
//             filePath: sourceFile.path,
//             fromExtension: cleanSrc,
//             targetExtension: targetExt,
//             fileType: category.toLowerCase(),
//             onProgress: (_) {},
//           );

//           final publicOutPath = p.join(
//             testFolder.path,
//             'CONVERTED_FROM_${sourceExt.toUpperCase()}_TO_${targetExt.toUpperCase()}.${targetExt.toLowerCase()}',
//           );
//           final publicFile = await tempConvertedFile.copy(publicOutPath);
//           stopwatch.stop();

//           final int targetSize = publicFile.lengthSync();
//           final double savingsRatio = (1.0 - (targetSize / sourceSize)) * 100;
//           final String sign = savingsRatio >= 0 ? '+' : '';

//           setState(() {
//             _logs.removeLast();
//             _logs.add(
//               '🎬 [CONVERTED] ${sourceExt.toUpperCase()} ➔ ${targetExt.toUpperCase()} | ⏱️ ${stopwatch.elapsedMilliseconds}ms | 📉 $sign${savingsRatio.toStringAsFixed(1)}%',
//             );
//           });
//         } catch (e) {
//           stopwatch.stop();
//           setState(() {
//             _logs.removeLast();
//             _logs.add(
//               '❌ [FAILED] ${sourceExt.toUpperCase()} ➔ ${targetExt.toUpperCase()} | Error: $e',
//             );
//           });
//         }
//         await Future.delayed(const Duration(milliseconds: 50));
//       }
//     }

//     setState(() {
//       _isRunning = false;
//       _logs.add('\n🎉 MATRIX COMPLETE! Check your Documents folder.');
//     });
//   }

//   void _clearConvertedFiles() async {
//     final testFolder = Directory(
//       '/storage/emulated/0/Documents/Velocity_Outputs',
//     );
//     if (testFolder.existsSync()) {
//       try {
//         final files = testFolder.listSync();
//         int deletedCount = 0;
//         for (var file in files) {
//           if (file is File) {
//             file.deleteSync();
//             deletedCount++;
//           }
//         }
//         setState(() {
//           _logs.clear();
//           _logs.add(
//             '🗑️ Cleaned $deletedCount public test assets successfully!',
//           );
//         });
//       } catch (e) {
//         setState(() => _logs.add('❌ Cleanup partition failure: $e'));
//       }
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       theme: ThemeData.dark(),
//       home: Scaffold(
//         appBar: AppBar(
//           title: const Text('Velocity Media Matrix UI'),
//           backgroundColor: Colors.deepPurple,
//           actions: [
//             IconButton(
//               icon: const Icon(Icons.copy_all),
//               tooltip: 'Copy all logs to clipboard',
//               onPressed: _logs.isEmpty
//                   ? null
//                   : () async {
//                       final allLogsText = _logs.join('\n');
//                       await Clipboard.setData(ClipboardData(text: allLogsText));
//                       if (mounted) {
//                         ScaffoldMessenger.of(context).showSnackBar(
//                           const SnackBar(content: Text('📋 Copied!')),
//                         );
//                       }
//                     },
//             ),
//           ],
//         ),
//         body: Column(
//           children: [
//             Padding(
//               padding: const EdgeInsets.all(16.0),
//               child: Row(
//                 children: [
//                   Expanded(
//                     child: ElevatedButton.icon(
//                       icon: const Icon(Icons.play_arrow),
//                       label: const Text('Run Full Validation Suite'),
//                       onPressed: _isRunning ? null : _runMatrixAnalytics,
//                     ),
//                   ),
//                   const SizedBox(width: 8),
//                   ElevatedButton(
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: Colors.redAccent,
//                     ),
//                     onPressed: _isRunning ? null : _clearConvertedFiles,
//                     child: const Icon(
//                       Icons.delete_forever,
//                       color: Colors.white,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//             if (_outputPathMessage.isNotEmpty)
//               Padding(
//                 padding: const EdgeInsets.symmetric(horizontal: 16.0),
//                 child: Text(
//                   _outputPathMessage,
//                   style: const TextStyle(
//                     fontSize: 11,
//                     color: Colors.grey,
//                     fontFamily: 'monospace',
//                   ),
//                   textAlign: TextAlign.center,
//                 ),
//               ),
//             const SizedBox(height: 10),
//             Expanded(
//               child: Container(
//                 margin: const EdgeInsets.symmetric(horizontal: 16),
//                 padding: const EdgeInsets.all(8),
//                 decoration: BoxDecoration(
//                   color: Colors.black,
//                   borderRadius: BorderRadius.circular(8),
//                   border: Border.all(color: Colors.grey[800]!),
//                 ),
//                 child: ListView.builder(
//                   itemCount: _logs.length,
//                   itemBuilder: (context, index) {
//                     final log = _logs[index];
//                     Color textColor = Colors.amberAccent;
//                     if (log.startsWith('🎬')) textColor = Colors.tealAccent;
//                     if (log.startsWith('🗜️')) textColor = Colors.orangeAccent;
//                     if (log.startsWith('❌')) textColor = Colors.redAccent;
//                     if (log.startsWith('📦'))
//                       textColor = Colors.lightBlueAccent;

//                     return Padding(
//                       padding: const EdgeInsets.symmetric(vertical: 4.0),
//                       child: Text(
//                         log,
//                         style: TextStyle(
//                           fontFamily: 'monospace',
//                           color: textColor,
//                           fontSize: 11,
//                         ),
//                       ),
//                     );
//                   },
//                 ),
//               ),
//             ),
//             const SizedBox(height: 16),
//           ],
//         ),
//       ),
//     );
//   }
// }
