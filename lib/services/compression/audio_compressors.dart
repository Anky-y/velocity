import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:velocity/models/operation_cancellation.dart';

import 'package:velocity/models/operation_failure.dart';
import 'package:velocity/services/conversion/video_audio_converters.dart';

class _AudioStreamProbe {
  final String codec;
  final int? channels;
  final int? sampleRate;

  const _AudioStreamProbe({
    required this.codec,
    this.channels,
    this.sampleRate,
  });
}

class _AudioProbe {
  final String format;
  final List<_AudioStreamProbe> streams;

  const _AudioProbe({required this.format, required this.streams});
}

class AudioCompressors {
  static Future<File> compressAudio({
    required String inputPath,
    required String outputPath,
    required String extension,
    required String bitrate,
    required String sampleRate,
    required String channels,
    required String flacCompressionLevel,
    required String wavEncoding,
    required void Function(double) onProgress,
    OperationCancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();
    final ext = extension.toLowerCase().replaceFirst('.', '').trim();

    const supported = {'mp3', 'm4a', 'ogg', 'flac', 'wav'};

    if (!supported.contains(ext)) {
      throw UnsupportedError('Audio compression is not supported for .$ext.');
    }

    onProgress(0.05);

    final source = await _probe(inputPath, isOutput: false);

    cancellationToken?.throwIfCancelled();
    if (!_matchesContainer(source.format, ext)) {
      throw OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.compatibility,
          code: 'audio_container_mismatch',
          message: 'The file contents do not match the .$ext extension.',
          technicalDetails: 'Detected container: ${source.format}',
        ),
      );
    }

    onProgress(0.15);

    final arguments = <String>[
      '-y',
      '-i',
      _quote(inputPath),
      '-map',
      '0:a',
      '-map_metadata',
      '0',
      '-vn',
      '-sn',
      '-dn',
    ];

    // Preserve original sample rate and channel count unless the
    // user explicitly selects another value.
    if (sampleRate != 'Keep') {
      final rate = _parseSampleRate(sampleRate);
      arguments.addAll(['-ar', rate.toString()]);
    }

    if (channels != 'Keep') {
      final channelCount = switch (channels) {
        'Mono' => 1,
        'Stereo' => 2,
        _ => throw ArgumentError('Unsupported channel setting: $channels'),
      };

      arguments.addAll(['-ac', channelCount.toString()]);
    }

    String? expectedCodec;
    var preserveOriginalWavPcm = false;

    switch (ext) {
      case 'mp3':
        expectedCodec = 'mp3';
        arguments.addAll([
          '-c:a',
          'libmp3lame',
          '-b:a',
          _normalizeBitrate(bitrate),
        ]);
        break;

      case 'm4a':
        expectedCodec = 'aac';
        arguments.addAll([
          '-c:a',
          'aac',
          '-b:a',
          _normalizeBitrate(bitrate),
          '-movflags',
          '+faststart',
        ]);
        break;

      case 'ogg':
        expectedCodec = 'vorbis';
        arguments.addAll([
          '-c:a',
          'libvorbis',
          '-b:a',
          _normalizeBitrate(bitrate),
        ]);
        break;

      case 'flac':
        expectedCodec = 'flac';

        final level = int.tryParse(flacCompressionLevel);

        if (level == null || level < 0 || level > 12) {
          throw ArgumentError(
            'FLAC compression level must be between 0 and 12.',
          );
        }

        arguments.addAll([
          '-c:a',
          'flac',
          '-compression_level',
          level.toString(),
        ]);
        break;

      case 'wav':
        if (wavEncoding == 'ADPCM') {
          // IMA ADPCM WAV supports mono and stereo, not arbitrary
          // multichannel layouts.
          final unsupportedTracks = channels == 'Keep'
              ? source.streams.where((stream) => (stream.channels ?? 0) > 2)
              : <_AudioStreamProbe>[];

          if (unsupportedTracks.isNotEmpty) {
            throw const OperationFailureException(
              OperationFailure(
                category: OperationFailureCategory.compatibility,
                code: 'wav_adpcm_channel_limit',
                message:
                    'ADPCM WAV compression supports mono or stereo audio. '
                    'This source has more than two channels.',
              ),
            );
          }

          expectedCodec = 'adpcm_ima_wav';

          arguments.addAll(['-c:a', 'adpcm_ima_wav']);
        } else if (wavEncoding == 'PCM') {
          final sourceCodecs = source.streams
              .map((stream) => stream.codec)
              .toSet();

          final allPcm = sourceCodecs.every(
            (codec) => codec.startsWith('pcm_'),
          );

          final settingsUnchanged = sampleRate == 'Keep' && channels == 'Keep';

          if (allPcm && settingsUnchanged) {
            // Preserve existing PCM bit depth and sample data exactly.
            // A remux alone is not advertised as compression.
            arguments.addAll(['-c:a', 'copy']);
            preserveOriginalWavPcm = true;
          } else {
            if (allPcm && sourceCodecs.length > 1) {
              throw const OperationFailureException(
                OperationFailure(
                  category: OperationFailureCategory.compatibility,
                  code: 'mixed_wav_pcm_codecs',
                  message:
                      'This WAV contains multiple PCM encodings. '
                      'Changing its audio settings in one operation '
                      'is not supported.',
                ),
              );
            }

            // If the source is already PCM, reuse its codec to avoid
            // silently reducing 24-bit or floating-point audio to 16-bit.
            // If the input is compressed audio in a WAV container,
            // decode it to standard 16-bit PCM.
            final pcmCodec = allPcm ? sourceCodecs.first : 'pcm_s16le';

            expectedCodec = pcmCodec;

            arguments.addAll(['-c:a', pcmCodec]);
          }
        } else {
          throw ArgumentError('Unsupported WAV encoding: $wavEncoding');
        }
        break;
    }

    arguments.add(_quote(outputPath));

    final command = arguments.join(' ');

    onProgress(0.2);

    await VideoAudioConverters.convertVideoAudioFormat(
      inputPath: inputPath,
      outputPath: outputPath,
      command: command,
      onProgress: onProgress,
      requiresAudioStream: true,
      cancellationToken: cancellationToken,
    );
    cancellationToken?.throwIfCancelled();
    final output = File(outputPath);

    if (!await output.exists() || await output.length() == 0) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.output,
          code: 'audio_output_missing',
          message: 'The audio encoder did not produce a usable file.',
        ),
      );
    }

    onProgress(0.85);

    final result = await _probe(outputPath, isOutput: true);

    if (!_matchesContainer(result.format, ext)) {
      throw OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.output,
          code: 'audio_output_container_invalid',
          message: 'The output is not a valid .$ext audio file.',
          technicalDetails: 'Detected container: ${result.format}',
        ),
      );
    }

    if (source.streams.length != result.streams.length) {
      throw const OperationFailureException(
        OperationFailure(
          category: OperationFailureCategory.output,
          code: 'audio_stream_count_changed',
          message: 'The output did not preserve the original audio tracks.',
        ),
      );
    }

    if (expectedCodec != null) {
      final invalidCodec = result.streams.any(
        (stream) => stream.codec != expectedCodec,
      );

      if (invalidCodec) {
        throw OperationFailureException(
          OperationFailure(
            category: OperationFailureCategory.output,
            code: 'audio_codec_mismatch',
            message: 'The output was encoded with an unexpected audio codec.',
            technicalDetails:
                'Expected: $expectedCodec. '
                'Received: ${result.streams.map((s) => s.codec).join(', ')}',
          ),
        );
      }
    }

    if (ext == 'wav' && wavEncoding == 'PCM' && preserveOriginalWavPcm) {
      final invalidPcm = result.streams.any(
        (stream) => !stream.codec.startsWith('pcm_'),
      );

      if (invalidPcm) {
        throw const OperationFailureException(
          OperationFailure(
            category: OperationFailureCategory.output,
            code: 'wav_pcm_validation_failed',
            message: 'The output did not retain PCM audio.',
          ),
        );
      }
    }

    // Validate sample rates and channel counts.
    for (var i = 0; i < source.streams.length; i++) {
      final original = source.streams[i];
      final compressed = result.streams[i];

      // If the user selected Keep, preserve the original values.
      if (sampleRate == 'Keep' &&
          original.sampleRate != null &&
          compressed.sampleRate != original.sampleRate) {
        throw const OperationFailureException(
          OperationFailure(
            category: OperationFailureCategory.output,
            code: 'audio_sample_rate_changed',
            message: 'The output did not preserve the original sample rate.',
          ),
        );
      }

      if (channels == 'Keep' &&
          original.channels != null &&
          compressed.channels != original.channels) {
        throw const OperationFailureException(
          OperationFailure(
            category: OperationFailureCategory.output,
            code: 'audio_channels_changed',
            message: 'The output did not preserve the original channel count.',
          ),
        );
      }

      // If the user explicitly selected a sample rate, verify it was applied.
      if (sampleRate != 'Keep') {
        final expectedRate = _parseSampleRate(sampleRate);

        if (compressed.sampleRate != expectedRate) {
          throw const OperationFailureException(
            OperationFailure(
              category: OperationFailureCategory.output,
              code: 'audio_target_sample_rate_not_applied',
              message: 'The requested sample rate was not applied.',
            ),
          );
        }
      }

      // If the user explicitly selected a channel count, verify it was applied.
      if (channels != 'Keep') {
        final expectedChannels = channels == 'Mono' ? 1 : 2;

        if (compressed.channels != expectedChannels) {
          throw const OperationFailureException(
            OperationFailure(
              category: OperationFailureCategory.output,
              code: 'audio_target_channels_not_applied',
              message: 'The requested channel setting was not applied.',
            ),
          );
        }
      }
    }

    onProgress(1.0);

    return output;
  }

  // ============================================================
  // FFPROBE
  // ============================================================

  static Future<_AudioProbe> _probe(
    String path, {
    required bool isOutput,
  }) async {
    try {
      final session = await FFprobeKit.getMediaInformation(path);
      final info = session.getMediaInformation();

      if (info == null) {
        throw Exception('FFprobe could not inspect the audio file.');
      }

      final audioStreams = info
          .getStreams()
          .where((stream) => stream.getType()?.toLowerCase() == 'audio')
          .toList();

      if (audioStreams.isEmpty) {
        throw OperationFailureException(
          OperationFailure(
            category: isOutput
                ? OperationFailureCategory.output
                : OperationFailureCategory.requirements,
            code: 'audio_stream_missing',
            message: isOutput
                ? 'The output contains no audio stream.'
                : 'This file does not contain an audio track.',
          ),
        );
      }

      final streamInfo = audioStreams.map((stream) {
        final properties = stream.getAllProperties() ?? <String, dynamic>{};

        final codec = properties['codec_name']?.toString();

        if (codec == null || codec.isEmpty) {
          throw Exception('FFprobe could not identify an audio codec.');
        }

        return _AudioStreamProbe(
          codec: codec,
          channels: int.tryParse(properties['channels']?.toString() ?? ''),
          sampleRate: int.tryParse(properties['sample_rate']?.toString() ?? ''),
        );
      }).toList();

      return _AudioProbe(format: info.getFormat() ?? '', streams: streamInfo);
    } on OperationFailureException {
      rethrow;
    } catch (error) {
      throw OperationFailureException(
        OperationFailure(
          category: isOutput
              ? OperationFailureCategory.output
              : OperationFailureCategory.source,
          code: isOutput ? 'audio_output_probe_failed' : 'audio_probe_failed',
          message: isOutput
              ? "Couldn't validate the compressed audio."
              : "Couldn't inspect the original audio.",
          technicalDetails: error.toString(),
        ),
      );
    }
  }

  // ============================================================
  // HELPERS
  // ============================================================

  static bool _matchesContainer(String format, String extension) {
    final value = format.toLowerCase();

    switch (extension) {
      case 'mp3':
        return value.contains('mp3');
      case 'm4a':
        return value.contains('m4a') ||
            value.contains('mp4') ||
            value.contains('mov');
      case 'ogg':
        return value.contains('ogg');
      case 'flac':
        return value.contains('flac');
      case 'wav':
        return value.contains('wav');
      default:
        return false;
    }
  }

  static String _normalizeBitrate(String bitrate) {
    final value = bitrate.toLowerCase().replaceAll('kbps', '').trim();

    final parsed = int.tryParse(value);

    if (parsed == null || parsed < 32 || parsed > 512) {
      throw ArgumentError('Invalid audio bitrate: $bitrate');
    }

    return '${parsed}k';
  }

  static int _parseSampleRate(String sampleRate) {
    final value = sampleRate
        .toLowerCase()
        .replaceAll('khz', '')
        .trim()
        .replaceAll(',', '.');

    final parsed = double.tryParse(value);

    if (parsed == null || parsed <= 0) {
      throw ArgumentError('Invalid sample rate: $sampleRate');
    }

    return (parsed * 1000).round();
  }

  static String _quote(String path) {
    return '"${path.replaceAll('"', r'\"')}"';
  }
}
