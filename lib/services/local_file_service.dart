import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'output_store_io.dart'
    if (dart.library.html) 'output_store_web.dart' as output_store;
import 'generated_output.dart';
import 'saved_output.dart';

export 'saved_output.dart';

class LocalFileService {
  LocalFileService({ImagePicker? imagePicker})
    : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;
  final output_store.OutputStore _outputStore = output_store.OutputStore();

  Future<XFile?> pickImage() {
    return _imagePicker.pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
    );
  }

  Future<Uint8List> compressImageBytes({
    required Uint8List inputBytes,
    required int quality,
    required int maxDimension,
  }) {
    if (quality < 1 || quality > 100) {
      throw RangeError.range(quality, 1, 100, 'quality');
    }
    if (maxDimension < 1) {
      throw RangeError.value(maxDimension, 'maxDimension');
    }
    return compute(_compressJpeg, {
      'bytes': inputBytes,
      'quality': quality,
      'maxDimension': maxDimension,
    });
  }

  Future<GeneratedOutput> compressImage({
    required XFile input,
    required int quality,
    required int maxDimension,
  }) async {
    final sourceBytes = await input.readAsBytes();
    final compressed = await compressImageBytes(
      inputBytes: sourceBytes,
      quality: quality,
      maxDimension: maxDimension,
    );
    final properties = await inspectImageBytes(compressed);
    return GeneratedOutput(
      name: 'image-${DateTime.now().millisecondsSinceEpoch}.jpg',
      mimeType: 'image/jpeg',
      bytes: compressed,
      previewBytes: compressed,
      previewMimeType: 'image/jpeg',
      summary: 'JPEG · ${properties.width} × ${properties.height}px',
      originalSizeInBytes: sourceBytes.length,
    );
  }

  Future<GeneratedOutput> imageToPdf(XFile input) async {
    final sourceBytes = await input.readAsBytes();
    final jpegBytes = await compressImageBytes(
      inputBytes: sourceBytes,
      quality: 92,
      maxDimension: 3000,
    );
    final decoded = img.decodeImage(jpegBytes);
    if (decoded == null) {
      throw const FormatException('This image could not be read.');
    }

    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: decoded.width > decoded.height
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4,
        build: (_) => pw.Center(
          child: pw.Image(pw.MemoryImage(jpegBytes), fit: pw.BoxFit.contain),
        ),
      ),
    );
    return GeneratedOutput(
      name: 'document-${DateTime.now().millisecondsSinceEpoch}.pdf',
      mimeType: 'application/pdf',
      bytes: await document.save(),
      previewBytes: jpegBytes,
      previewMimeType: 'image/jpeg',
      summary: 'PDF · 1 page',
      originalSizeInBytes: sourceBytes.length,
    );
  }

  Future<List<SavedOutput>> listOutputs() => _outputStore.listOutputs();

  Future<SavedOutput> saveOutput(
    Uint8List bytes, {
    required String name,
    required String mimeType,
  }) {
    return _outputStore.saveOutput(bytes, name: name, mimeType: mimeType);
  }

  Future<void> downloadAgain(SavedOutput output) =>
      _outputStore.downloadAgain(output);

  Future<ImageProperties> inspectImageBytes(Uint8List bytes) async {
    final result = await compute(_inspectImage, bytes);
    return ImageProperties(
      width: result['width']! as int,
      height: result['height']! as int,
      format: result['format']! as String,
    );
  }
}

class ImageProperties {
  const ImageProperties({
    required this.width,
    required this.height,
    required this.format,
  });

  final int width;
  final int height;
  final String format;
}

Map<String, Object> _inspectImage(Uint8List inputBytes) {
  final decoded = img.decodeImage(inputBytes);
  if (decoded == null) {
    throw const FormatException(
      'This file is not a supported image. Try a JPG or PNG.',
    );
  }
  final format = img.findFormatForData(inputBytes);
  return {
    'width': decoded.width,
    'height': decoded.height,
    'format': switch (format) {
      img.ImageFormat.jpg => 'JPEG',
      img.ImageFormat.png => 'PNG',
      img.ImageFormat.gif => 'GIF',
      img.ImageFormat.bmp => 'BMP',
      img.ImageFormat.tiff => 'TIFF',
      _ => 'Image',
    },
  };
}

Uint8List _compressJpeg(Map<String, Object> request) {
  final inputBytes = request['bytes']! as Uint8List;
  final quality = request['quality']! as int;
  final maxDimension = request['maxDimension']! as int;
  final decoded = img.decodeImage(inputBytes);
  if (decoded == null) {
    throw const FormatException(
      'This file is not a supported image. Try a JPG or PNG.',
    );
  }

  final oriented = img.bakeOrientation(decoded);
  final longestSide = oriented.width > oriented.height
      ? oriented.width
      : oriented.height;
  final resized = longestSide > maxDimension
      ? img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? maxDimension : null,
          height: oriented.height > oriented.width ? maxDimension : null,
          interpolation: img.Interpolation.average,
        )
      : oriented;
  final opaque = img.Image(
    width: resized.width,
    height: resized.height,
    numChannels: 3,
  );
  img.fill(opaque, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(opaque, resized);
  return img.encodeJpg(opaque, quality: quality);
}
