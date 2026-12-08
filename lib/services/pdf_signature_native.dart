import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart' as allocator;
import 'package:image/image.dart' as img;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;

void stampPdfSignature({
  required int documentHandle,
  required Uint8List signaturePng,
  required int pageNumber,
  required double leftFraction,
  required double topFraction,
  required double widthFraction,
}) {
  final signature = img.decodePng(signaturePng);
  if (signature == null) {
    throw const FormatException('The signature image could not be decoded.');
  }

  final bgra = Uint8List(signature.width * signature.height * 4);
  var offset = 0;
  for (var y = 0; y < signature.height; y++) {
    for (var x = 0; x < signature.width; x++) {
      final pixel = signature.getPixel(x, y);
      bgra[offset++] = pixel.b.toInt();
      bgra[offset++] = pixel.g.toInt();
      bgra[offset++] = pixel.r.toInt();
      bgra[offset++] = pixel.a.toInt();
    }
  }

  final buffer = allocator.malloc<ffi.Uint8>(bgra.length);
  buffer.asTypedList(bgra.length).setAll(0, bgra);
  final bindings = pdfium.getPdfium();
  pdfium.FPDF_BITMAP? bitmap;
  pdfium.FPDF_PAGE? page;
  pdfium.FPDF_PAGEOBJECT? imageObject;
  final loadedPages = allocator.malloc<pdfium.FPDF_PAGE>();
  try {
    final createdBitmap = bindings.FPDFBitmap_CreateEx(
      signature.width,
      signature.height,
      pdfium.FPDFBitmap_BGRA,
      buffer.cast(),
      signature.width * 4,
    );
    if (createdBitmap.address == 0) {
      throw StateError('The signature image could not be prepared.');
    }
    bitmap = createdBitmap;

    final document = pdfium.FPDF_DOCUMENT.fromAddress(documentHandle);
    final loadedPage = bindings.FPDF_LoadPage(document, pageNumber - 1);
    if (loadedPage.address == 0) {
      throw StateError('The selected PDF page could not be opened.');
    }
    page = loadedPage;

    final pageWidth = bindings.FPDF_GetPageWidthF(loadedPage);
    final pageHeight = bindings.FPDF_GetPageHeightF(loadedPage);
    final rotation = bindings.FPDFPage_GetRotation(loadedPage);
    if (pageWidth <= 0 ||
        pageHeight <= 0 ||
        !pageWidth.isFinite ||
        !pageHeight.isFinite ||
        rotation < 0 ||
        rotation > 3) {
      throw StateError('The selected PDF page has invalid dimensions.');
    }

    final placement = _placementInPdfCoordinates(
      pageWidth: pageWidth,
      pageHeight: pageHeight,
      rotation: rotation,
      leftFraction: leftFraction,
      topFraction: topFraction,
      widthFraction: widthFraction,
      signatureAspectRatio: signature.width / signature.height,
    );
    final newImageObject = bindings.FPDFPageObj_NewImageObj(document);
    if (newImageObject.address == 0) {
      throw StateError('The signature could not be added to the PDF.');
    }
    imageObject = newImageObject;

    loadedPages.value = loadedPage;
    if (bindings.FPDFImageObj_SetBitmap(
          loadedPages,
          1,
          newImageObject,
          createdBitmap,
        ) ==
        0) {
      throw StateError('The signature image could not be embedded in the PDF.');
    }
    if (bindings.FPDFImageObj_SetMatrix(
          newImageObject,
          placement.width,
          0,
          0,
          placement.height,
          placement.left,
          placement.bottom,
        ) ==
        0) {
      throw StateError('The signature could not be positioned on the page.');
    }

    final objectToInsert = newImageObject;
    imageObject = null;
    if (bindings.FPDFPage_InsertObject(loadedPage, objectToInsert) == 0) {
      throw StateError('The signature could not be added to the PDF page.');
    }
    if (bindings.FPDFPage_GenerateContent(loadedPage) == 0) {
      throw StateError('The signed PDF page could not be saved.');
    }
  } finally {
    if (imageObject != null && imageObject.address != 0) {
      bindings.FPDFPageObj_Destroy(imageObject);
    }
    if (page != null && page.address != 0) {
      bindings.FPDF_ClosePage(page);
    }
    if (bitmap != null && bitmap.address != 0) {
      bindings.FPDFBitmap_Destroy(bitmap);
    }
    allocator.malloc.free(loadedPages);
    allocator.malloc.free(buffer);
  }
}

({double left, double bottom, double width, double height})
_placementInPdfCoordinates({
  required double pageWidth,
  required double pageHeight,
  required int rotation,
  required double leftFraction,
  required double topFraction,
  required double widthFraction,
  required double signatureAspectRatio,
}) {
  final displayedAspectRatio = rotation.isOdd
      ? pageHeight / pageWidth
      : pageWidth / pageHeight;
  final heightFraction =
      widthFraction * displayedAspectRatio / signatureAspectRatio;

  return switch (rotation) {
    0 => (
      left: leftFraction * pageWidth,
      bottom: pageHeight - (topFraction + heightFraction) * pageHeight,
      width: widthFraction * pageWidth,
      height: heightFraction * pageHeight,
    ),
    1 => (
      left: topFraction * pageWidth,
      bottom: leftFraction * pageHeight,
      width: heightFraction * pageWidth,
      height: widthFraction * pageHeight,
    ),
    2 => (
      left: (1 - leftFraction - widthFraction) * pageWidth,
      bottom: topFraction * pageHeight,
      width: widthFraction * pageWidth,
      height: heightFraction * pageHeight,
    ),
    3 => (
      left: (1 - topFraction - heightFraction) * pageWidth,
      bottom: (1 - leftFraction - widthFraction) * pageHeight,
      width: heightFraction * pageWidth,
      height: widthFraction * pageHeight,
    ),
    _ => throw ArgumentError.value(rotation, 'rotation'),
  };
}
