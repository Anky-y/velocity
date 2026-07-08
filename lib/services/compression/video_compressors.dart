import 'dart:io';
import 'package:flutter/material.dart';
import 'package:velocity/services/conversion/videoAudio_converters.dart';

class VideoCompressors {
  static Future<File> compressVideo({
    required String inputPath,
    required String outputPath,
    required String extension, // 🚀 Added to detect native family
    required int crf,
    required String resolution,
    required String frameRate,
    required String audioBitrate,
    required void Function(double)? onProgress,
  }) async {
    List<String> videoFilters = [];
    final cleanExt = extension.toLowerCase().replaceAll('.', '').trim();

    if (resolution == '1080p') videoFilters.add('scale=-2:1080');
    if (resolution == '720p') videoFilters.add('scale=-2:720');
    if (resolution == '480p') videoFilters.add('scale=-2:480');

    if (frameRate != 'Keep Original') {
      final fpsValue = frameRate.replaceAll(' FPS', '').trim();
      videoFilters.add('fps=$fpsValue');
    }

    final vfString = videoFilters.isNotEmpty
        ? '-vf "${videoFilters.join(',')}"'
        : '';
    final abValue = audioBitrate == 'Keep'
        ? ''
        : '-b:a ${audioBitrate.replaceAll(' kbps', 'k')}';

    // 🚀 Match the compression parameters to the video's original codec family
    String compressionFlags = '';
    if (cleanExt == 'webm') {
      compressionFlags = '-c:v libvpx-vp9 -crf $crf -b:v 0 -c:a libopus';
    } else if (cleanExt == 'mp4' || cleanExt == 'mkv' || cleanExt == 'mov') {
      compressionFlags = '-c:v libx264 -crf $crf -c:a aac';
    } else {
      // For any other formats, let FFmpeg use the native container default encoder
      // and compress via global target quality flag factors
      compressionFlags = '-q:v 4';
    }

    final command =
        '-y -i "$inputPath" $compressionFlags $vfString $abValue "$outputPath"';

    print("COMMANDDDDDDDDDDDDDDD: $command");

    return VideoAudioConverters.convertVideoAudioFormat(inputPath: inputPath,
      outputPath: outputPath,
      command: command,
      onProgress: onProgress,
    );
  }
}
