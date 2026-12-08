import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';

import 'saved_output.dart';

class OutputStore {
  static final List<SavedOutput> _outputs = [];

  Future<List<SavedOutput>> listOutputs() async {
    return List.unmodifiable(_outputs);
  }

  Future<SavedOutput> saveOutput(
    Uint8List bytes, {
    required String name,
    required String mimeType,
  }) async {
    final now = DateTime.now();
    final file = XFile.fromData(bytes, name: name, mimeType: mimeType);
    final output = SavedOutput(
      file: file,
      sizeInBytes: bytes.length,
      modifiedAt: now,
    );
    _outputs.insert(0, output);

    _download(bytes, name, mimeType);
    return output;
  }

  Future<void> downloadAgain(SavedOutput output) async {
    final bytes = await output.file.readAsBytes();
    _download(
      bytes,
      output.file.name,
      output.file.mimeType ?? 'application/octet-stream',
    );
  }

  void _download(Uint8List bytes, String name, String mimeType) {
    final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes], mimeType));
    try {
      html.AnchorElement(href: url)
        ..download = name
        ..click();
    } finally {
      Timer(const Duration(seconds: 1), () => html.Url.revokeObjectUrl(url));
    }
  }
}
