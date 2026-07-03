import 'dart:typed_data';
import 'package:image/image.dart' as img;

class ImageCompressors {
  static List<int> compressImageFormat(
    img.Image source, {
    required int quality,
    required String resizeStrategy,
  }) {
    img.Image processedImage = source;

    // Apply scaling manipulations if set by the user
    if (resizeStrategy == '75%') {
      processedImage = img.copyResize(
        source,
        width: (source.width * 0.75).toInt(),
      );
    } else if (resizeStrategy == '50%') {
      processedImage = img.copyResize(
        source,
        width: (source.width * 0.50).toInt(),
      );
    }

    // Re-encode back to safe bytes applying the UI requested optimization quality matrix
    return img.encodeJpg(processedImage, quality: quality);
  }
}
