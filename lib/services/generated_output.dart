import 'dart:typed_data';

class GeneratedOutput {
  const GeneratedOutput({
    required this.name,
    required this.mimeType,
    required this.bytes,
    required this.summary,
    this.previewBytes,
    this.previewMimeType,
    this.previewText,
    this.originalSizeInBytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;
  final String summary;
  final Uint8List? previewBytes;
  final String? previewMimeType;
  final String? previewText;
  final int? originalSizeInBytes;
}
