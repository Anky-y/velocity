# Velocity QA test suites

These are on-device integration tests. They call the app's real `ConversionManager` and
`CompressionManager`; they do not implement a second conversion engine.

## Run

Connect an Android device or start an emulator, then run from the repository root:

```bash
flutter pub get
flutter devices
flutter test integration_test/conversion_matrix_test.dart -d <device-id>
flutter test integration_test/compression_matrix_test.dart -d <device-id>
```

Run the suites separately. The conversion matrix deliberately exercises every pair
advertised by `FormatRegistry.conversionRules`, including pairs that may currently
be unsupported by the implementation. A failure is useful evidence that the app
advertises a route it cannot complete.

## What is checked

- **Conversion:** every registered source-to-target pair; output exists and is
  non-empty; image signatures and decoding; media streams, container and duration;
  PDF page structure; DOCX/XLSX ZIP structure; text/subtitle structure; and
  preservation of a text sentinel for document-to-document conversions.
- **Compression:** each registered input extension; output exists, is non-empty,
  and matches the declared output format/container. Input and output sizes and
  elapsed time are printed for comparison.

A smaller output is not a universal pass condition: some formats (lossless
compression, already-compressed media, or document copy fallbacks) may legitimately
remain the same size or grow. The current suite checks integrity, not subjective
quality or a guaranteed compression ratio.

## Results

Flutter's test reporter records each case as passed, failed, or skipped. The
console also prints a concise `[PASS]` / `[FAIL]` line with timing and output
size. Fixture-generation failures are skipped with a reason; they are not counted
as passes. If a format cannot be generated on a particular device, use a known-good
fixture from `Velocity_Test_Kit.zip` and add a fixture loader for that format.

## Important limitations

- These suites require Android/device execution because the app uses native
  FFmpeg, image-compression, OCR, and platform plugins.
- The media fixture generator uses FFmpeg's lavfi test pattern and sine source.
  Codec availability varies by the FFmpeg build; unavailable fixture generation
  is reported as skipped.
- Image OCR is checked only for the app's Latin OCR path. The generated image
  contains a large, high-contrast English sentinel.
- Compression settings are representative defaults. The suite currently checks
  output integrity and records size; it does not prove that every UI setting
  (resize, metadata stripping, DPI, etc.) has an effect.
- PDF compression may be a no-op on some fixtures; valid output is still required.
- A passing test means the generated output passed these structural checks. It
  does not replace opening representative files in third-party viewers or manual
  visual/audio quality review.
