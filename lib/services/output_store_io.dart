import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:path_provider/path_provider.dart';

import 'saved_output.dart';

class OutputStore {
  Future<List<SavedOutput>> listOutputs() async {
    final directory = await _outputDirectory();
    final outputs = <SavedOutput>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;

      final stat = await entity.stat();
      outputs.add(
        SavedOutput(
          file: XFile(entity.path),
          sizeInBytes: stat.size,
          modifiedAt: stat.modified,
        ),
      );
    }
    outputs.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return outputs;
  }

  Future<SavedOutput> saveOutput(
    Uint8List bytes, {
    required String name,
    required String mimeType,
  }) async {
    final directory = await _outputDirectory();
    final file = File('${directory.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    final stat = await file.stat();
    return SavedOutput(
      file: XFile(file.path, mimeType: mimeType),
      sizeInBytes: stat.size,
      modifiedAt: stat.modified,
    );
  }

  Future<void> downloadAgain(SavedOutput output) async {
    throw UnsupportedError(
      'Use the share action to export files on this device.',
    );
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
