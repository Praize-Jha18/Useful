import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:useful_tools/services/local_file_service.dart';

void main() {
  final service = LocalFileService();

  test('compresses to JPEG and respects the maximum dimension', () async {
    final source = img.Image(width: 800, height: 400, numChannels: 3);
    img.fill(source, color: img.ColorRgb8(90, 140, 180));
    final sourceBytes = Uint8List.fromList(img.encodePng(source));

    final result = await service.compressImageBytes(
      inputBytes: sourceBytes,
      quality: 80,
      maxDimension: 200,
    );
    final decoded = img.decodeImage(result);

    expect(decoded, isNotNull);
    expect(decoded!.width, 200);
    expect(decoded.height, 100);
    expect(img.findFormatForData(result), img.ImageFormat.jpg);
  });

  test('reports unsupported image bytes as an error', () async {
    expect(
      () => service.compressImageBytes(
        inputBytes: Uint8List.fromList([0, 1, 2, 3]),
        quality: 80,
        maxDimension: 200,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('limits the long edge for portrait images', () async {
    final source = img.Image(width: 300, height: 900, numChannels: 3);
    img.fill(source, color: img.ColorRgb8(90, 140, 180));
    final result = await service.compressImageBytes(
      inputBytes: Uint8List.fromList(img.encodePng(source)),
      quality: 80,
      maxDimension: 200,
    );
    final decoded = img.decodeImage(result);

    expect(decoded, isNotNull);
    expect(decoded!.width, 67);
    expect(decoded.height, 200);
  });

  test('flattens transparent pixels onto white for JPEG output', () async {
    final source = img.Image(width: 4, height: 4, numChannels: 4);
    img.fill(source, color: img.ColorRgba8(0, 0, 0, 0));
    final result = await service.compressImageBytes(
      inputBytes: Uint8List.fromList(img.encodePng(source)),
      quality: 95,
      maxDimension: 200,
    );
    final decoded = img.decodeImage(result)!;
    final pixel = decoded.getPixel(2, 2);

    expect(pixel.r, greaterThan(245));
    expect(pixel.g, greaterThan(245));
    expect(pixel.b, greaterThan(245));
  });
}
