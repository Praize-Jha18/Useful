import 'dart:typed_data';

void stampPdfSignature({
  required int documentHandle,
  required Uint8List signaturePng,
  required int pageNumber,
  required double leftFraction,
  required double topFraction,
  required double widthFraction,
}) {
  throw const FormatException(
    'PDF signing is available in the installed app, not the web version.',
  );
}
