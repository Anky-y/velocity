import 'package:image/image.dart' as img;

class ImageConverters {
  /// Encodes a decoded image into the requested output format.
  ///
  /// The ImageProcessingEngine supplies the first frame/page.
  /// Animated GIF -> video conversions are handled separately by FFmpeg.
  static List<int> convertImageFormat(
    img.Image decodedImage,
    String targetExtension,
  ) {
    final cleanTarget = targetExtension
        .toLowerCase()
        .replaceAll('.', '')
        .trim();

    switch (cleanTarget) {
      case 'jpg':
      case 'jpeg':
        return img.encodeJpg(decodedImage, quality: 85);

      case 'png':
        return img.encodePng(decodedImage);

      case 'gif':
        return img.encodeGif(decodedImage, singleFrame: true);

      case 'bmp':
        return img.encodeBmp(decodedImage);

      case 'ico':
        final resizedImage =
            decodedImage.width > 256 || decodedImage.height > 256
            ? img.copyResize(
                decodedImage,
                width: decodedImage.width >= decodedImage.height ? 256 : null,
                height: decodedImage.height > decodedImage.width ? 256 : null,
              )
            : decodedImage;

        return img.encodeIco(resizedImage);

      case 'webp':
        return img.encodeWebP(decodedImage);

      case 'tif':
      case 'tiff':
        return img.encodeTiff(decodedImage, singleFrame: true);

      default:
        throw Exception(
          "Format '$cleanTarget' is not supported by the image encoder.",
        );
    }
  }
}
