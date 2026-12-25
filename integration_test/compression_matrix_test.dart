import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:test/test.dart' show markTestSkipped;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/data/format_registry.dart';
import 'package:velocity/services/compression/compression_manager.dart';

import 'support/velocity_qa_support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory qaDirectory;
  final fixtures = <String, File>{};
  final fixtureErrors = <String, String>{};

  setUpAll(() async {
    final root = await Directory.systemTemp.createTemp('velocity_compression_qa_');
    qaDirectory = Directory(p.join(root.path, 'compression'));
    await qaDirectory.create(recursive: true);

    for (final extension in FormatRegistry.extensionToCategory.keys) {
      final fixture = await VelocityQaSupport.createFixture(extension, qaDirectory);
      if (fixture.isAvailable) {
        final unique = File(p.join(qaDirectory.path, 'input_$extension.$extension'));
        await fixture.file!.copy(unique.path);
        fixtures[extension] = unique;
      } else {
        fixtureErrors[extension] = fixture.skipReason ?? 'Fixture unavailable.';
      }
    }
  });

  tearDownAll(() async {
    if (await qaDirectory.exists()) {
      await qaDirectory.parent.delete(recursive: true);
    }
  });

  group('Velocity compression checklist', () {
    for (final extension in FormatRegistry.extensionToCategory.keys) {
      test('compress .$extension', () async {
        final input = fixtures[extension];
        if (input == null) {
          markTestSkipped('.$extension compression: ${fixtureErrors[extension]}');
        }

        final stopwatch = Stopwatch()..start();
        try {
          final output = await CompressionManager.execute(
            filePath: input.path,
            extension: extension,
            onProgress: (_) {},
            imageQuality: 70,
            imageResize: 'Keep Original',
            videoQuality: 28,
            videoResolution: 'Keep Original',
            videoFrameRate: 'Keep Original',
            videoAudioQuality: 'Keep',
            audioBitrate: '96 kbps',
            audioSampleRate: '44.1kHz',
            audioChannels: 'Stereo',
            pdfImageQuality: 60,
            pdfDownscaleDpi: '150 DPI',
            pdfRemoveMetadata: true,
          );

          await VelocityQaSupport.validateOutput(output, extension);
          stopwatch.stop();

          final inputSize = await input.length();
          final outputSize = await output.length();
          final ratio = inputSize == 0 ? 0 : outputSize / inputSize;

          print(
            '[PASS] .$extension compression | '
            '${stopwatch.elapsedMilliseconds} ms | '
            '$inputSize → $outputSize bytes | '
            'size ratio: ${(ratio * 100).toStringAsFixed(1)}%',
          );
        } catch (error, stack) {
          stopwatch.stop();
          print('[FAIL] .$extension compression | $error');
          Error.throwWithStackTrace(
            TestFailure('.$extension compression failed: $error'),
            stack,
          );
        }
      });
    }
  });
}
