import 'dart:io';

import 'package:velocity/services/conversion/video_audio_converters.dart';

class AudioCompressors {
  static Future<File> compressAudio({
    required String inputPath,
    required String outputPath,
    required String bitrate,
    required String sampleRate,
    required String channels,
    required void Function(double)? onProgress,
  }) async {
    final abValue = bitrate.replaceAll(' kbps', 'k');
    final acValue = channels == 'Mono' ? '1' : '2';

    String arFilter = '';
    if (sampleRate != 'Keep') {
      arFilter = '-ar ${sampleRate.replaceAll('kHz', '000')}';
    }

    // 🚀 Stripping "-c:a aac" forces FFmpeg to maintain the file's native format codec
    // while lowering the bitrate density and channels.
    final command =
        '-y -i "$inputPath" -vn -b:a $abValue -ac $acValue $arFilter "$outputPath"';

    return VideoAudioConverters.convertVideoAudioFormat(
      inputPath: inputPath,
      outputPath: outputPath,
      command: command,
      onProgress: onProgress,
    );
  }
}
