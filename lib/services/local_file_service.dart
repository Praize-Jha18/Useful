import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class SavedOutput {
  const SavedOutput({
    required this.file,
    required this.sizeInBytes,
    required this.modifiedAt,
  });

  final File file;
  final int sizeInBytes;
  final DateTime modifiedAt;
}

class LocalFileService {
  LocalFileService({ImagePicker? imagePicker})
    : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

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

  Future<File> compressImage({
    required XFile input,
    required int quality,
    required int maxDimension,
  }) async {
    final bytes = await input.readAsBytes();
    final compressed = await compressImageBytes(
      inputBytes: bytes,
      quality: quality,
      maxDimension: maxDimension,
    );
    return _saveOutput(
      compressed,
      'image-${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
  }

  Future<File> imageToPdf(XFile input) async {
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
    return _saveOutput(
      await document.save(),
      'document-${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  Future<List<SavedOutput>> listOutputs() async {
    final directory = await _outputDirectory();
    final outputs = <SavedOutput>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;

      final stat = await entity.stat();
      outputs.add(
        SavedOutput(
          file: entity,
          sizeInBytes: stat.size,
          modifiedAt: stat.modified,
        ),
      );
    }
    outputs.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return outputs;
  }

  Future<File> _saveOutput(Uint8List bytes, String name) async {
    final directory = await _outputDirectory();
    final output = File('${directory.path}/$name');
    await output.writeAsBytes(bytes, flush: true);
    return output;
  }

  Future<Directory> _outputDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory('${documents.path}/Useful/outputs');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }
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
