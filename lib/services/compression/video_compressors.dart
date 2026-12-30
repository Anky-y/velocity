import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:velocity/models/operation_cancellation.dart';

import 'package:velocity/models/operation_failure.dart';
import 'package:velocity/services/conversion/video_audio_converters.dart';

class _VideoStreamProbe {
  final int index;
  final String codec;
  final int width;
  final int height;
  final int rotationDegrees;
  final double? averageFrameRate;
  final double? nominalFrameRate;
  final int? frameCount;
  final double? duration;

  const _VideoStreamProbe({
    required this.index,
    required this.codec,
    required this.width,
    required this.height,
    required this.rotationDegrees,
    this.averageFrameRate,
    this.nominalFrameRate,
    this.frameCount,
    this.duration,
  });
}

class _AudioStreamProbe {
  final int index;
  final String codec;
  final int? channels;

  const _AudioStreamProbe({
    required this.index,
    required this.codec,
    this.channels,
  });
}

class _ExtraStreamProbe {
  final int index;
  final String codec;

  const _ExtraStreamProbe({required this.index, required this.codec});
}

class _VideoProbe {
  final String format;
  final List<_VideoStreamProbe> videoStreams;
  final List<_AudioStreamProbe> audioStreams;
  final List<_ExtraStreamProbe> subtitleStreams;
  final List<_ExtraStreamProbe> attachmentStreams;

  const _VideoProbe({
    required this.format,
    required this.videoStreams,
    required this.audioStreams,
    required this.subtitleStreams,
    required this.attachmentStreams,
  });
}

class _Dimensions {
  final int width;
  final int height;

  const _Dimensions(this.width, this.height);
}

class VideoCompressors {
  static Future<File> compressVideo({
    required String inputPath,
    required String outputPath,
    required String extension,
    required int crf,
    required String resolution,
    required void Function(double)? onProgress,
    OperationCancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();
    final ext = extension.toLowerCase().replaceFirst('.', '').trim();

    const supportedExtensions = {'mp4', 'mov', 'webm', 'avi', 'mkv'};

    if (!supportedExtensions.contains(ext)) {
      throw UnsupportedError(
        'Video compression is not supported for .$ext files.',
      );
    }

    if (!{'Original', '1080p', '720p', '480p'}.contains(resolution)) {
      throw ArgumentError('Unsupported video resolution: $resolution');
    }

    final quality = crf.clamp(1, 51);

    onProgress?.call(0.05);

    // ------------------------------------------------------------
    // 1. INSPECT SOURCE
    // ------------------------------------------------------------

    final source = await _probe(inputPath, isOutput: false);

    if (!_matchesContainer(source.format, ext)) {
      _fail(
        OperationFailureCategory.compatibility,
        'video_container_mismatch',
        'The file contents do not match the .$ext extension.',
        'Detected container: ${source.format}',
      );
    }

    if (source.videoStreams.isEmpty) {
      _fail(
        OperationFailureCategory.requirements,
        'video_stream_missing',
        'This file does not contain a usable video stream.',
      );
    }

    onProgress?.call(0.15);

    // ------------------------------------------------------------
    // 2. CHECK STREAM COMPATIBILITY
    // ------------------------------------------------------------

    for (final subtitle in source.subtitleStreams) {
      if (!_canCopySubtitle(ext, subtitle.codec)) {
        _fail(
          OperationFailureCategory.compatibility,
          'video_subtitle_incompatible',
          'This video contains embedded subtitles that cannot be safely '
              'preserved in the selected container.',
          'Container: $ext. Subtitle codec: ${subtitle.codec}',
        );
      }
    }

    if (source.attachmentStreams.isNotEmpty && ext != 'mkv') {
      _fail(
        OperationFailureCategory.compatibility,
        'video_attachment_incompatible',
        'This video contains embedded attachments that cannot be safely '
            'preserved in the selected container.',
        'Attachments are supported by the MKV compression path.',
      );
    }

    // Select audio passthrough only when every audio track is compatible
    // with the target container.
    final audioEncoder = _selectAudioEncoder(ext, source.audioStreams);

    // ------------------------------------------------------------
    // 3. BUILD FFMPEG COMMAND
    // ------------------------------------------------------------

    final arguments = <String>['-y', '-i', _quote(inputPath)];

    // Retain every actual video stream.
    // Attached cover images are excluded during probing.
    for (final stream in source.videoStreams) {
      arguments.addAll(['-map', '0:${stream.index}']);
    }

    // Retain every audio track, including alternate languages.
    for (final stream in source.audioStreams) {
      arguments.addAll(['-map', '0:${stream.index}']);
    }

    // Retain compatible embedded subtitles.
    for (final stream in source.subtitleStreams) {
      arguments.addAll(['-map', '0:${stream.index}']);
    }

    // MKV can retain embedded attachments such as subtitle fonts.
    for (final stream in source.attachmentStreams) {
      arguments.addAll(['-map', '0:${stream.index}']);
    }

    arguments.addAll([
      '-map_metadata',
      '0',
      '-map_chapters',
      '0',

      // Do not deliberately duplicate or drop frames to force a new FPS.
      '-fps_mode:v',
      'passthrough',

      '-max_muxing_queue_size',
      '2048',
    ]);

    // ------------------------------------------------------------
    // 4. VIDEO ENCODER
    // ------------------------------------------------------------

    final videoCodec = _videoCodecFor(ext);

    arguments.addAll(['-c:v', videoCodec]);

    switch (ext) {
      case 'mp4':
      case 'mov':
      case 'mkv':
        arguments.addAll(['-preset', 'veryfast', '-crf', quality.toString()]);
        break;

      case 'webm':
        arguments.addAll([
          '-crf',
          quality.toString(),
          '-b:v',
          '0',
          '-deadline',
          'good',
          '-cpu-used',
          '4',
        ]);
        break;

      case 'avi':
        // MPEG-4 Part 2 uses qscale rather than x264-style CRF.
        // Convert the shared 1–51 quality setting into its 2–31 range.
        final qscale = 2 + (((quality - 1) * 29) / 50).round();

        arguments.addAll(['-vtag', 'XVID', '-q:v', qscale.toString()]);
        break;
    }

    // ------------------------------------------------------------
    // 5. RESOLUTION LIMIT
    // ------------------------------------------------------------

    final scaleFilter = _buildScaleFilter(resolution);

    if (scaleFilter != null) {
      arguments.addAll(['-vf', _quote(scaleFilter)]);
    }

    // ------------------------------------------------------------
    // 6. AUDIO HANDLING
    // ------------------------------------------------------------

    if (source.audioStreams.isNotEmpty) {
      if (audioEncoder == 'copy') {
        arguments.addAll(['-c:a', 'copy']);
      } else {
        arguments.addAll(['-c:a', audioEncoder]);

        // Do not force a new sample rate or channel count.
        // Let the encoder retain the source layout where supported.
        if (audioEncoder != 'pcm_s16le') {
          arguments.addAll([
            '-b:a',
            _automaticAudioBitrate(ext, source.audioStreams),
          ]);
        }
      }
    }

    // ------------------------------------------------------------
    // 7. SUBTITLES AND ATTACHMENTS
    // ------------------------------------------------------------

    if (source.subtitleStreams.isNotEmpty) {
      arguments.addAll(['-c:s', 'copy']);
    }

    if (source.attachmentStreams.isNotEmpty) {
      arguments.addAll(['-c:t', 'copy']);
    }

    // MP4 and MOV should be fast-start optimized.
    if (ext == 'mp4' || ext == 'mov') {
      arguments.addAll(['-movflags', '+faststart']);
    }

    // Explicitly select the requested container.
    arguments.addAll(['-f', _outputMuxer(ext), _quote(outputPath)]);

    final command = arguments.join(' ');

    // ------------------------------------------------------------
    // 8. RUN FFMPEG
    // ------------------------------------------------------------

    await VideoAudioConverters.convertVideoAudioFormat(
      inputPath: inputPath,
      outputPath: outputPath,
      command: command,
      onProgress: onProgress,
      cancellationToken: cancellationToken,
    );
    cancellationToken?.throwIfCancelled();
    final output = File(outputPath);

    if (!await output.exists() || await output.length() <= 0) {
      _fail(
        OperationFailureCategory.output,
        'video_output_missing',
        'The video encoder did not produce a usable file.',
      );
    }

    onProgress?.call(0.85);

    // ------------------------------------------------------------
    // 9. VALIDATE THE ACTUAL OUTPUT
    // ------------------------------------------------------------

    final result = await _probe(outputPath, isOutput: true);

    _validateOutput(
      source: source,
      result: result,
      extension: ext,
      resolution: resolution,
      expectedVideoCodec: _expectedVideoCodec(ext),
      audioEncoder: audioEncoder,
    );

    onProgress?.call(1.0);

    return output;
  }

  // ============================================================
  // ENCODER SELECTION
  // ============================================================

  static String _videoCodecFor(String extension) {
    switch (extension) {
      case 'mp4':
      case 'mov':
      case 'mkv':
        return 'libx264';

      case 'webm':
        return 'libvpx-vp9';

      case 'avi':
        return 'mpeg4';

      default:
        throw UnsupportedError('Unsupported video codec.');
    }
  }

  static String _expectedVideoCodec(String extension) {
    switch (extension) {
      case 'mp4':
      case 'mov':
      case 'mkv':
        return 'h264';

      case 'webm':
        return 'vp9';

      case 'avi':
        return 'mpeg4';

      default:
        throw UnsupportedError('Unsupported video codec.');
    }
  }

  static String _outputMuxer(String extension) {
    switch (extension) {
      case 'mp4':
        return 'mp4';
      case 'mov':
        return 'mov';
      case 'webm':
        return 'webm';
      case 'avi':
        return 'avi';
      case 'mkv':
        return 'matroska';
      default:
        throw UnsupportedError('Unsupported output container.');
    }
  }

  static String _selectAudioEncoder(
    String extension,
    List<_AudioStreamProbe> streams,
  ) {
    if (streams.isEmpty) return 'none';

    if (streams.every((stream) => _canCopyAudio(extension, stream.codec))) {
      return 'copy';
    }

    switch (extension) {
      case 'mp4':
      case 'mov':
        return 'aac';

      case 'webm':
        return 'libopus';

      case 'avi':
        final channels = streams.map((s) => s.channels).toList();

        // MP3 is limited to mono/stereo.
        if (channels.every((value) => value != null && value <= 2)) {
          return 'libmp3lame';
        }

        // AC-3 supports multichannel audio up to 5.1.
        if (channels.every((value) => value != null && value <= 6)) {
          return 'ac3';
        }

        // For unusual layouts, retain the channels with uncompressed PCM.
        return 'pcm_s16le';

      case 'mkv':
        // Matroska supports a broad range of audio codecs.
        return 'copy';

      default:
        throw UnsupportedError('No compatible audio encoder is available.');
    }
  }

  static bool _canCopyAudio(String extension, String codec) {
    switch (extension) {
      case 'mp4':
        return {'aac', 'mp3', 'ac3', 'eac3', 'alac'}.contains(codec);

      case 'mov':
        return {'aac', 'mp3', 'ac3', 'eac3', 'alac'}.contains(codec) ||
            codec.startsWith('pcm_') ||
            codec.startsWith('adpcm_');

      case 'webm':
        return codec == 'opus' || codec == 'vorbis';

      case 'avi':
        return codec == 'mp3' ||
            codec == 'ac3' ||
            codec.startsWith('pcm_') ||
            {'adpcm_ima_wav', 'adpcm_ms'}.contains(codec);

      case 'mkv':
        return true;

      default:
        return false;
    }
  }

  static String _automaticAudioBitrate(
    String extension,
    List<_AudioStreamProbe> streams,
  ) {
    final maxChannels = streams
        .map((stream) => stream.channels ?? 2)
        .fold<int>(0, (previous, value) => value > previous ? value : previous);

    if (extension == 'webm') {
      return maxChannels >= 6 ? '256k' : '160k';
    }

    if (extension == 'avi') {
      if (maxChannels > 2) return '384k';
      return '192k';
    }

    if (maxChannels >= 6) return '384k';
    if (maxChannels >= 3) return '256k';

    return '192k';
  }

  // ============================================================
  // RESOLUTION
  // ============================================================

  static String? _buildScaleFilter(String resolution) {
    if (resolution == 'Original') return null;

    late final int landscapeWidth;
    late final int landscapeHeight;

    switch (resolution) {
      case '1080p':
        landscapeWidth = 1920;
        landscapeHeight = 1080;
        break;

      case '720p':
        landscapeWidth = 1280;
        landscapeHeight = 720;
        break;

      case '480p':
        landscapeWidth = 854;
        landscapeHeight = 480;
        break;

      default:
        throw ArgumentError('Unsupported resolution: $resolution');
    }

    // The orientation-aware bounds handle portrait and landscape video.
    // min(iw, ...) and min(ih, ...) ensure that smaller sources are never
    // enlarged. The aspect ratio is retained.
    return "scale="
        "w='min(iw,if(gte(iw,ih),$landscapeWidth,$landscapeHeight))':"
        "h='min(ih,if(gte(iw,ih),$landscapeHeight,$landscapeWidth))':"
        "force_original_aspect_ratio=decrease:"
        "force_divisible_by=2";
  }

  // ============================================================
  // SUBTITLE COMPATIBILITY
  // ============================================================

  static bool _canCopySubtitle(String extension, String codec) {
    switch (extension) {
      case 'mkv':
        return true;

      case 'webm':
        return codec == 'webvtt';

      case 'mp4':
      case 'mov':
        return codec == 'mov_text';

      case 'avi':
        return false;

      default:
        return false;
    }
  }

  // ============================================================
  // FFPROBE
  // ============================================================

  static Future<_VideoProbe> _probe(
    String path, {
    required bool isOutput,
  }) async {
    try {
      final session = await FFprobeKit.getMediaInformation(path);
      final info = session.getMediaInformation();

      if (info == null) {
        throw Exception('FFprobe could not inspect the video file.');
      }

      final videoStreams = <_VideoStreamProbe>[];
      final audioStreams = <_AudioStreamProbe>[];
      final subtitleStreams = <_ExtraStreamProbe>[];
      final attachmentStreams = <_ExtraStreamProbe>[];

      for (final stream in info.getStreams()) {
        final type = stream.getType()?.toLowerCase();
        final properties = Map<String, dynamic>.from(
          stream.getAllProperties() ?? {},
        );

        final index = _intValue(properties['index']);

        if (index == null) {
          continue;
        }

        final codec = properties['codec_name']?.toString() ?? '';

        if (type == 'video') {
          // Ignore attached cover images. They are not video tracks.
          if (_isAttachedPicture(properties)) {
            continue;
          }

          final width = _intValue(properties['width']) ?? 0;
          final height = _intValue(properties['height']) ?? 0;

          if (width <= 0 || height <= 0 || codec.isEmpty) {
            continue;
          }

          videoStreams.add(
            _VideoStreamProbe(
              index: index,
              codec: codec,
              width: width,
              height: height,
              rotationDegrees: _rotationDegrees(properties),
              averageFrameRate: _rationalValue(properties['avg_frame_rate']),
              nominalFrameRate: _rationalValue(properties['r_frame_rate']),
              frameCount: _intValue(properties['nb_frames']),
              duration: _doubleValue(properties['duration']),
            ),
          );
        } else if (type == 'audio') {
          if (codec.isEmpty) {
            throw Exception('FFprobe could not identify an audio codec.');
          }

          audioStreams.add(
            _AudioStreamProbe(
              index: index,
              codec: codec,
              channels: _intValue(properties['channels']),
            ),
          );
        } else if (type == 'subtitle') {
          subtitleStreams.add(_ExtraStreamProbe(index: index, codec: codec));
        } else if (type == 'attachment') {
          attachmentStreams.add(_ExtraStreamProbe(index: index, codec: codec));
        }
      }

      return _VideoProbe(
        format: info.getFormat() ?? '',
        videoStreams: videoStreams,
        audioStreams: audioStreams,
        subtitleStreams: subtitleStreams,
        attachmentStreams: attachmentStreams,
      );
    } on OperationFailureException {
      rethrow;
    } catch (error) {
      throw OperationFailureException(
        OperationFailure(
          category: isOutput
              ? OperationFailureCategory.output
              : OperationFailureCategory.source,
          code: isOutput
              ? 'video_output_probe_failed'
              : 'video_source_probe_failed',
          message: isOutput
              ? "Couldn't validate the compressed video."
              : "Couldn't inspect the original video.",
          technicalDetails: error.toString(),
        ),
      );
    }
  }

  // ============================================================
  // OUTPUT VALIDATION
  // ============================================================

  static void _validateOutput({
    required _VideoProbe source,
    required _VideoProbe result,
    required String extension,
    required String resolution,
    required String expectedVideoCodec,
    required String audioEncoder,
  }) {
    if (!_matchesContainer(result.format, extension)) {
      _fail(
        OperationFailureCategory.output,
        'video_output_container_invalid',
        'The output is not a valid .$extension video.',
        'Detected container: ${result.format}',
      );
    }

    if (result.videoStreams.isEmpty ||
        result.videoStreams.length != source.videoStreams.length) {
      _fail(
        OperationFailureCategory.output,
        'video_stream_count_changed',
        'The output did not preserve all original video tracks.',
      );
    }

    for (final stream in result.videoStreams) {
      if (stream.codec != expectedVideoCodec) {
        _fail(
          OperationFailureCategory.output,
          'video_codec_mismatch',
          'The output was encoded with an unexpected video codec.',
          'Expected: $expectedVideoCodec. Received: ${stream.codec}',
        );
      }
    }

    if (result.audioStreams.length != source.audioStreams.length) {
      _fail(
        OperationFailureCategory.output,
        'video_audio_stream_count_changed',
        'The output did not preserve all original audio tracks.',
      );
    }

    final expectedAudioCodec = _expectedAudioCodec(audioEncoder);

    for (var i = 0; i < source.audioStreams.length; i++) {
      final original = source.audioStreams[i];
      final compressed = result.audioStreams[i];

      final codecMatches = audioEncoder == 'copy'
          ? compressed.codec == original.codec
          : compressed.codec == expectedAudioCodec;

      if (!codecMatches) {
        _fail(
          OperationFailureCategory.output,
          'video_audio_codec_mismatch',
          'An audio track was encoded with an unexpected codec.',
          'Expected: ${audioEncoder == 'copy' ? original.codec : expectedAudioCodec}. '
              'Received: ${compressed.codec}',
        );
      }

      if (original.channels != null &&
          compressed.channels != original.channels) {
        _fail(
          OperationFailureCategory.output,
          'video_audio_channels_changed',
          'The output did not preserve an audio track channel count.',
          'Original: ${original.channels}. Output: ${compressed.channels}',
        );
      }
    }

    if (result.subtitleStreams.length != source.subtitleStreams.length) {
      _fail(
        OperationFailureCategory.output,
        'video_subtitle_stream_count_changed',
        'The output did not preserve all embedded subtitle tracks.',
      );
    }

    for (var i = 0; i < source.subtitleStreams.length; i++) {
      if (source.subtitleStreams[i].codec != result.subtitleStreams[i].codec) {
        _fail(
          OperationFailureCategory.output,
          'video_subtitle_codec_changed',
          'An embedded subtitle track was changed unexpectedly.',
        );
      }
    }

    if (result.attachmentStreams.length != source.attachmentStreams.length) {
      _fail(
        OperationFailureCategory.output,
        'video_attachment_count_changed',
        'The output did not preserve all embedded attachments.',
      );
    }

    for (var i = 0; i < source.attachmentStreams.length; i++) {
      if (source.attachmentStreams[i].codec !=
          result.attachmentStreams[i].codec) {
        _fail(
          OperationFailureCategory.output,
          'video_attachment_changed',
          'An embedded attachment was changed unexpectedly.',
        );
      }
    }

    _validateVideoTiming(source, result);
    _validateResolution(source, result, resolution);
  }

  static String _expectedAudioCodec(String encoder) {
    switch (encoder) {
      case 'aac':
        return 'aac';
      case 'libopus':
        return 'opus';
      case 'libmp3lame':
        return 'mp3';
      case 'ac3':
        return 'ac3';
      case 'pcm_s16le':
        return 'pcm_s16le';
      default:
        return encoder;
    }
  }

  static void _validateVideoTiming(_VideoProbe source, _VideoProbe result) {
    for (var i = 0; i < source.videoStreams.length; i++) {
      final original = source.videoStreams[i];
      final compressed = result.videoStreams[i];

      if (original.frameCount != null &&
          compressed.frameCount != null &&
          original.frameCount != compressed.frameCount) {
        _fail(
          OperationFailureCategory.output,
          'video_frame_count_changed',
          'The output did not preserve the original video frame count.',
          'Original: ${original.frameCount}. Output: ${compressed.frameCount}',
        );
      }

      final originalRate =
          original.averageFrameRate ?? original.nominalFrameRate;
      final compressedRate =
          compressed.averageFrameRate ?? compressed.nominalFrameRate;

      if (originalRate != null && compressedRate != null && originalRate > 0) {
        final difference = (originalRate - compressedRate).abs();
        final tolerance = originalRate * 0.025;

        if (difference > tolerance) {
          _fail(
            OperationFailureCategory.output,
            'video_frame_rate_changed',
            'The output frame rate differs from the original video.',
            'Original: ${originalRate.toStringAsFixed(3)} FPS. '
                'Output: ${compressedRate.toStringAsFixed(3)} FPS',
          );
        }
      }

      if (original.duration != null && compressed.duration != null) {
        final difference = (original.duration! - compressed.duration!).abs();
        final tolerance = original.duration! * 0.03;

        if (difference > (tolerance > 1 ? tolerance : 1)) {
          _fail(
            OperationFailureCategory.output,
            'video_duration_changed',
            'The output duration differs unexpectedly from the original.',
          );
        }
      }
    }
  }

  static void _validateResolution(
    _VideoProbe source,
    _VideoProbe result,
    String resolution,
  ) {
    for (var i = 0; i < source.videoStreams.length; i++) {
      final original = _displayDimensions(source.videoStreams[i]);
      final compressed = _displayDimensions(result.videoStreams[i]);

      // A compression operation must never increase the source dimensions.
      if (compressed.width > original.width + 1 ||
          compressed.height > original.height + 1) {
        _fail(
          OperationFailureCategory.output,
          'video_was_upscaled',
          'The output dimensions are larger than the original video.',
        );
      }

      if (resolution == 'Original') {
        continue;
      }

      final landscape = original.width >= original.height;

      late final int maxWidth;
      late final int maxHeight;

      switch (resolution) {
        case '1080p':
          maxWidth = landscape ? 1920 : 1080;
          maxHeight = landscape ? 1080 : 1920;
          break;

        case '720p':
          maxWidth = landscape ? 1280 : 720;
          maxHeight = landscape ? 720 : 1280;
          break;

        case '480p':
          maxWidth = landscape ? 854 : 480;
          maxHeight = landscape ? 480 : 854;
          break;

        default:
          continue;
      }

      if (compressed.width > maxWidth + 1 ||
          compressed.height > maxHeight + 1) {
        _fail(
          OperationFailureCategory.output,
          'video_resolution_limit_exceeded',
          'The output exceeds the selected maximum resolution.',
        );
      }
    }
  }

  static _Dimensions _displayDimensions(_VideoStreamProbe stream) {
    final rotation = ((stream.rotationDegrees % 360) + 360) % 360;

    if (rotation == 90 || rotation == 270) {
      return _Dimensions(stream.height, stream.width);
    }

    return _Dimensions(stream.width, stream.height);
  }

  // ============================================================
  // CONTAINER AND PROBE HELPERS
  // ============================================================

  static bool _matchesContainer(String format, String extension) {
    final formats = format
        .toLowerCase()
        .split(',')
        .map((value) => value.trim())
        .toSet();

    switch (extension) {
      case 'mp4':
      case 'mov':
        return formats.contains('mov') || formats.contains('mp4');

      case 'webm':
        return formats.contains('webm');

      case 'mkv':
        return formats.contains('matroska');

      case 'avi':
        return formats.contains('avi');

      default:
        return false;
    }
  }

  static bool _isAttachedPicture(Map<String, dynamic> properties) {
    final disposition = properties['disposition'];

    if (disposition is Map) {
      return disposition['attached_pic']?.toString() == '1';
    }

    return false;
  }

  static int _rotationDegrees(Map<String, dynamic> properties) {
    final sideData = properties['side_data_list'];

    if (sideData is List) {
      for (final item in sideData) {
        if (item is Map && item['rotation'] != null) {
          final rotation = double.tryParse(item['rotation'].toString());

          if (rotation != null) return rotation.round();
        }
      }
    }

    final tags = properties['tags'];

    if (tags is Map && tags['rotate'] != null) {
      final rotation = double.tryParse(tags['rotate'].toString());

      if (rotation != null) return rotation.round();
    }

    return 0;
  }

  static int? _intValue(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;

    return int.tryParse(value.toString());
  }

  static double? _doubleValue(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();

    return double.tryParse(value.toString());
  }

  static double? _rationalValue(dynamic value) {
    if (value == null) return null;

    final text = value.toString();

    if (text.isEmpty || text == 'N/A') return null;

    if (text.contains('/')) {
      final parts = text.split('/');

      if (parts.length != 2) return null;

      final numerator = double.tryParse(parts[0]);
      final denominator = double.tryParse(parts[1]);

      if (numerator == null || denominator == null || denominator == 0) {
        return null;
      }

      return numerator / denominator;
    }

    return double.tryParse(text);
  }

  static String _quote(String path) {
    return '"${path.replaceAll('"', r'\"')}"';
  }

  static Never _fail(
    OperationFailureCategory category,
    String code,
    String message, [
    String? technicalDetails,
  ]) {
    throw OperationFailureException(
      OperationFailure(
        category: category,
        code: code,
        message: message,
        technicalDetails: technicalDetails,
      ),
    );
  }
}
