import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:test/test.dart' show markTestSkipped;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:velocity/data/format_registry.dart';
import 'package:velocity/services/conversion/conversion_manager.dart';

import 'support/velocity_qa_support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory qaDirectory;
  final fixtures = <String, File>{};
  final fixtureErrors = <String, String>{};

  setUpAll(() async {
    final root = await Directory.systemTemp.createTemp('velocity_conversion_qa_');
    qaDirectory = Directory(p.join(root.path, 'conversion'));
    await qaDirectory.create(recursive: true);

    for (final source in FormatRegistry.conversionRules.keys) {
      final fixture = await VelocityQaSupport.createFixture(source, qaDirectory);
      if (fixture.isAvailable) {
        final unique = File(p.join(qaDirectory.path, 'input_$source.$source'));
        await fixture.file!.copy(unique.path);
        fixtures[source] = unique;
      } else {
        fixtureErrors[source] = fixture.skipReason ?? 'Fixture unavailable.';
      }
    }
  });

  tearDownAll(() async {
    if (await qaDirectory.exists()) {
      await qaDirectory.parent.delete(recursive: true);
    }
  });

  group('Velocity conversion matrix', () {
    for (final entry in FormatRegistry.conversionRules.entries) {
      final source = entry.key;
      for (final target in entry.value) {
        test('$source → $target', () async {
          final input = fixtures[source];
          if (input == null) {
            markTestSkipped('$source → $target: ${fixtureErrors[source]}');
          }

          final category = FormatRegistry.extensionToCategory[source];
          final stopwatch = Stopwatch()..start();

          try {
            final output = await ConversionManager.execute(
              filePath: input.path,
              fromExtension: source,
              targetExtension: target,
              fileType: category,
              onProgress: (_) {},
            );

            await VelocityQaSupport.validateOutput(
              output,
              target,
              expectedText: VelocityQaSupport.expectedTextForConversion(source, target),
            );

            stopwatch.stop();
            print(
              '[PASS] $source → $target | '
              '${stopwatch.elapsedMilliseconds} ms | '
              '${await output.length()} bytes',
            );
          } catch (error, stack) {
            stopwatch.stop();
            print('[FAIL] $source → $target | $error');
            Error.throwWithStackTrace(
              TestFailure('$source → $target failed: $error'),
              stack,
            );
          }
        });
      }
    }
  });
}
