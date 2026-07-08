import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit_config.dart'; // 🚀 IMPORT THIS FOR STABLE STATS

class VideoAudioConverters {
  static Future<File> convertVideoAudioFormat({
    required String inputPath,
    required String outputPath,
    required String command,
    void Function(double progress)? onProgress,
  }) async {
    final completer = Completer<File>();

    // Wrap the passed progress function with a loud print statement
    void wrappedOnProgress(double val) {
      debugPrint('📢 ONPROGRESS() CALLED WITH VALUE: ${(val * 100).toStringAsFixed(1)}%');
      if (onProgress != null) {
        onProgress(val);
      }
    }

    debugPrint('\n====================================================');
    debugPrint('🚀 STARTING FFMPEG CONVERSION PIPELINE');
    debugPrint('📁 INPUT PATH: $inputPath');
    debugPrint('💻 COMMAND: $command');
    debugPrint('====================================================\n');

    // 1. Fetch the total duration
    double totalDuration = 0.0;
    try {
      final session = await FFprobeKit.getMediaInformation(inputPath);
      final info = session.getMediaInformation();
      final durationStr = info?.getDuration();
      
      if (durationStr != null) {
        totalDuration = double.tryParse(durationStr) ?? 0.0;
        debugPrint('⏱️ SUCCESS: DURATION CALCULATED AS $totalDuration SECONDS');
      } else {
        debugPrint('⚠️ WARNING: FFPROBE RETURNED A NULL DURATION STRING!');
      }
    } catch (e) {
      debugPrint('❌ ERROR: COULD NOT GET MEDIA DURATION: $e');
    }

    // 2. Enable global statistics monitoring explicitly
    if (totalDuration > 0.0) {
      FFmpegKitConfig.enableStatisticsCallback((statistics) {
        final timeInMs = statistics.getTime(); 
        if (timeInMs > 0) {
          final currentSeconds = timeInMs / 1000.0;
          double progress = currentSeconds / totalDuration;
          
          debugPrint('🔄 STATS ENGINE DETECTED -> RAW TIME: $timeInMs ms | EMITTING PROGRESS');
          
          if (progress > 0.99) progress = 0.99;
          if (progress < 0.01) progress = 0.01;
          
          wrappedOnProgress(progress);
        }
      });
    }

    // 3. Execute FFmpeg
    await FFmpegKit.executeAsync(
      command,
      // --- COMPLETION CALLBACK ---
      (session) async {
        // Disable the global statistics callback when finished to avoid leaks
        FFmpegKitConfig.enableStatisticsCallback(null);

        final returnCode = await session.getReturnCode();
        if (ReturnCode.isSuccess(returnCode)) {
          debugPrint('✅ FFMPEG SUCCESS! SNAPPING PROGRESS TO 100%');
          wrappedOnProgress(1.0); 
          completer.complete(File(outputPath));
        } else {
          final logs = await session.getAllLogsAsString();
          debugPrint('❌ CRITICAL: FFMPEG FAILED!');
          debugPrint('❌ LOGS: $logs');
          completer.completeError(Exception("FFmpeg failed: $logs"));
        }
      },
      // --- LOG CALLBACK ---
      null, 
      // --- LOCAL STATISTICS CALLBACK ---
      null,
    );

    return completer.future;
  }
}