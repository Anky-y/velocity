import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit_config.dart';

import 'package:velocity/models/operation_failure.dart';
import 'package:velocity/models/operation_cancellation.dart';

class VideoAudioConverters {
  static Future<File> convertVideoAudioFormat({
    required String inputPath,
    required String outputPath,
    required String command,
    void Function(double progress)? onProgress,
    bool requiresAudioStream = false,
    OperationCancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();

    final completer = Completer<File>();

    void wrappedOnProgress(double value) {
      if (cancellationToken?.isCancelled ?? false) return;

      onProgress?.call(value);
    }

    double totalDuration = 0;

    try {
      cancellationToken?.throwIfCancelled();

      final session = await FFprobeKit.getMediaInformation(inputPath);

      cancellationToken?.throwIfCancelled();

      final info = session.getMediaInformation();

      if (requiresAudioStream) {
        if (info == null) {
          throw const OperationFailureException(
            OperationFailure(
              category: OperationFailureCategory.source,
              code: 'source_probe_failed',
              message: "Couldn't inspect this file.",
            ),
          );
        }

        final streams = info.getStreams();

        final hasAudioStream = streams.any(
          (stream) => stream.getType()?.toLowerCase() == 'audio',
        );

        if (!hasAudioStream) {
          throw const OperationFailureException(
            OperationFailure(
              category: OperationFailureCategory.requirements,
              code: 'missing_audio_track',
              message: 'No audio track to extract.',
            ),
          );
        }
      }

      final durationString = info?.getDuration();

      if (durationString != null) {
        totalDuration = double.tryParse(durationString) ?? 0;
      }
    } on OperationCancelledException {
      rethrow;
    } on OperationFailureException {
      rethrow;
    } catch (error) {
      if (cancellationToken?.isCancelled ?? false) {
        throw const OperationCancelledException();
      }

      if (requiresAudioStream) {
        throw OperationFailureException(
          OperationFailure(
            category: OperationFailureCategory.source,
            code: 'source_probe_failed',
            message: "Couldn't inspect this file.",
            technicalDetails: error.toString(),
          ),
        );
      }
    }

    cancellationToken?.throwIfCancelled();

    if (totalDuration > 0) {
      FFmpegKitConfig.enableStatisticsCallback((statistics) {
        if (cancellationToken?.isCancelled ?? false) return;

        final timeInMs = statistics.getTime();

        if (timeInMs <= 0) return;

        final currentSeconds = timeInMs / 1000.0;

        final progress = (currentSeconds / totalDuration)
            .clamp(0.01, 0.99)
            .toDouble();

        wrappedOnProgress(progress);
      });
    }

    void disableStatistics() {
      FFmpegKitConfig.enableStatisticsCallback(null);
    }

    try {
      final session = await FFmpegKit.executeAsync(
        command,
        (completedSession) async {
          if (completer.isCompleted) return;

          disableStatistics();

          if (cancellationToken?.isCancelled ?? false) {
            completer.completeError(const OperationCancelledException());
            return;
          }

          final returnCode = await completedSession.getReturnCode();

          if (cancellationToken?.isCancelled ?? false) {
            completer.completeError(const OperationCancelledException());
            return;
          }

          if (ReturnCode.isSuccess(returnCode)) {
            wrappedOnProgress(1.0);
            completer.complete(File(outputPath));
          } else {
            final logs = await completedSession.getAllLogsAsString();

            completer.completeError(Exception('FFmpeg failed: $logs'));
          }
        },
        null,
        null,
      );

      void cancelSession() {
        FFmpegKit.cancel(session.getSessionId());
      }

      cancellationToken?.registerCancelHandler(cancelSession);

      // Handles cancellation between session creation and registration.
      if (cancellationToken?.isCancelled ?? false) {
        cancelSession();
      }

      try {
        return await completer.future;
      } finally {
        cancellationToken?.unregisterCancelHandler(cancelSession);
        disableStatistics();
      }
    } catch (error) {
      disableStatistics();

      if (cancellationToken?.isCancelled ?? false) {
        throw const OperationCancelledException();
      }

      rethrow;
    }
  }
}
