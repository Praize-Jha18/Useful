import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cross_file/cross_file.dart';
import 'package:docs_gee/docs_gee.dart' as docs;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' as pdfrx;

import 'generated_output.dart';
import 'pdf_signature_stub.dart'
    if (dart.library.io) 'pdf_signature_native.dart' as pdfSignature;

class DocumentPageSize {
  const DocumentPageSize({required this.width, required this.height});

  final double width;
  final double height;
}

class DocumentSelection {
  const DocumentSelection({
    required this.file,
    required this.bytes,
    required this.summary,
    this.pageCount,
    this.pageSizes = const [],
    this.previewBytes,
    this.previewText,
  });

  final XFile file;
  final Uint8List bytes;
  final String summary;
  final int? pageCount;
  final List<DocumentPageSize> pageSizes;
  final Uint8List? previewBytes;
  final String? previewText;
}

class DocumentToolService {
  static Future<void>? _initialization;

  Future<List<XFile>> pickFiles({
    required String extension,
    required bool allowMultiple,
  }) async {
    final group = switch (extension) {
      'pdf' => const XTypeGroup(
        label: 'PDF documents',
        extensions: ['pdf'],
        mimeTypes: ['application/pdf'],
        uniformTypeIdentifiers: ['com.adobe.pdf'],
      ),
      'docx' => const XTypeGroup(
        label: 'Word documents',
        extensions: ['docx'],
        mimeTypes: [
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ],
        uniformTypeIdentifiers: [
          'org.openxmlformats.wordprocessingml.document',
        ],
      ),
      _ => throw ArgumentError.value(extension, 'extension'),
    };

    if (allowMultiple) {
      return openFiles(acceptedTypeGroups: [group]);
    }
    final file = await openFile(acceptedTypeGroups: [group]);
    return file == null ? [] : [file];
  }

  Future<DocumentSelection> inspect(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const FormatException('The selected document is empty.');
    }

    final extension = _extension(file.name);
    if (extension == 'pdf') {
      final document = await _openPdf(bytes, file.name);
      try {
        final pages = document.pages;
        if (pages.isEmpty) {
          throw const FormatException('This PDF does not contain any pages.');
        }
        final preview = await _renderPagePng(pages.first, maxWidth: 720);
        final text = await pages.first.loadSearchText(ensureLoaded: true);
        return DocumentSelection(
          file: file,
          bytes: bytes,
          pageCount: pages.length,
          pageSizes: pages
              .map(
                (page) =>
                    DocumentPageSize(width: page.width, height: page.height),
              )
              .toList(),
          summary: 'PDF · ${pages.length} ${pages.length == 1 ? 'page' : 'pages'}',
          previewBytes: preview,
          previewText: text?.trim().isNotEmpty == true
              ? text!.trim().substring(0, math.min(text.trim().length, 500).toInt())
              : null,
        );
      } finally {
        await document.dispose();
      }
    }

    if (extension == 'docx') {
      final document = docs.DocxReader().read(bytes);
      final paragraphs = document.paragraphs;
      final text = paragraphs
          .map((paragraph) => paragraph.plainText)
          .where((paragraph) => paragraph.trim().isNotEmpty)
          .join('\n');
      final tableCount = document.tables.length;
      final previewText = text.trim();
      return DocumentSelection(
        file: file,
        bytes: bytes,
        summary:
            'Word · ${paragraphs.length} ${paragraphs.length == 1 ? 'paragraph' : 'paragraphs'}'
            '${tableCount == 0 ? '' : ' · $tableCount ${tableCount == 1 ? 'table' : 'tables'}'}',
        previewText: previewText.isEmpty
            ? null
            : previewText.substring(0, math.min(previewText.length, 500)),
      );
    }

    throw FormatException('Unsupported document type: .$extension');
  }

  Future<GeneratedOutput> pdfToWord(DocumentSelection input) async {
    final document = await _openPdf(input.bytes, input.file.name);
    try {
      final paragraphs = <docs.DocxParagraph>[];
      final extractedPages = <String>[];
      for (final page in document.pages) {
        final text = (await page.loadSearchText(ensureLoaded: true) ?? '').trim();
        if (text.isEmpty) continue;
        extractedPages.add(text);
        paragraphs.add(
          docs.DocxParagraph.text(text, pageBreakBefore: paragraphs.isNotEmpty),
        );
      }

      if (paragraphs.isEmpty) {
        throw const FormatException(
          'No selectable text was found. Scanned PDFs need OCR, which is not '
          'included in this on-device converter.',
        );
      }

      final wordDocument = docs.DocxDocument(
        title: _baseName(input.file.name),
        paragraphs: paragraphs,
      );
      final bytes = docs.DocxGenerator().generate(wordDocument);
      final previewText = extractedPages.join('\n\n');
      return GeneratedOutput(
        name: '${_baseName(input.file.name)}.docx',
        mimeType:
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        bytes: bytes,
        summary:
            'Extracted text from ${extractedPages.length} pages. Original layout, '
            'images, and scanned text are not preserved.',
        previewText: previewText.substring(
          0,
          math.min(previewText.length, 1200).toInt(),
        ),
        originalSizeInBytes: input.bytes.length,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<GeneratedOutput> wordToPdf(DocumentSelection input) async {
    final document = docs.DocxReader().read(input.bytes);
    final bytes = docs.PdfGenerator().generate(document);
    final preview = await _previewPdf(bytes);
    return GeneratedOutput(
      name: '${_baseName(input.file.name)}.pdf',
      mimeType: 'application/pdf',
      bytes: bytes,
      previewBytes: preview,
      previewMimeType: 'image/png',
      summary:
          'Converted on-device. Complex Word layout, embedded images, and '
          'unsupported objects may be omitted.',
      originalSizeInBytes: input.bytes.length,
    );
  }

  Future<GeneratedOutput> pdfToImages(DocumentSelection input) async {
    final document = await _openPdf(input.bytes, input.file.name);
    try {
      final archive = Archive();
      Uint8List? preview;
      for (final (index, page) in document.pages.indexed) {
        final bytes = await _renderPagePng(page, maxWidth: 1800);
        preview ??= bytes;
        final name = 'page-${(index + 1).toString().padLeft(3, '0')}.png';
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
      }

      if (archive.files.isEmpty || preview == null) {
        throw const FormatException('This PDF does not contain any pages.');
      }
      final zipBytes = ZipEncoder().encode(archive);
      return GeneratedOutput(
        name: '${_baseName(input.file.name)}-pages.zip',
        mimeType: 'application/zip',
        bytes: Uint8List.fromList(zipBytes),
        previewBytes: preview,
        previewMimeType: 'image/png',
        summary:
            'Exported ${document.pages.length} pages as PNG images in a ZIP file.',
        originalSizeInBytes: input.bytes.length,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<GeneratedOutput> mergePdfs(
    List<DocumentSelection> inputs,
  ) async {
    if (inputs.length < 2) {
      throw const FormatException('Choose at least two PDF files to merge.');
    }
    final sources = <pdfrx.PdfDocument>[];
    pdfrx.PdfDocument? merged;
    try {
      for (final input in inputs) {
        sources.add(await _openPdf(input.bytes, input.file.name));
      }
      final destination = await pdfrx.PdfDocument.createNew(
        sourceName: 'merged.pdf',
      );
      merged = destination;
      destination.pages = sources.expand((document) => document.pages).toList();
      final bytes = await destination.encodePdf();
      return GeneratedOutput(
        name: 'merged-${DateTime.now().millisecondsSinceEpoch}.pdf',
        mimeType: 'application/pdf',
        bytes: bytes,
        previewBytes: await _previewPdf(bytes),
        previewMimeType: 'image/png',
        summary:
            'Combined ${inputs.length} PDFs into ${destination.pages.length} pages.',
        originalSizeInBytes: inputs.fold<int>(
          0,
          (total, input) => total + input.bytes.length,
        ),
      );
    } finally {
      if (merged != null) await merged.dispose();
      for (final source in sources) {
        await source.dispose();
      }
    }
  }

  Future<GeneratedOutput> splitPdf(
    DocumentSelection input, {
    required List<int> splitAfterPages,
  }) async {
    final source = await _openPdf(input.bytes, input.file.name);
    try {
      final pageCount = source.pages.length;
      final boundaries = splitAfterPages.toSet().toList()..sort();
      if (boundaries.isEmpty ||
          boundaries.any((page) => page < 1 || page >= pageCount)) {
        throw FormatException(
          'Enter page numbers from 1 to ${math.max(1, pageCount - 1)} to split '
          'this PDF into parts.',
        );
      }

      final parts = <List<pdfrx.PdfPage>>[];
      var firstPageIndex = 0;
      for (final boundary in boundaries) {
        parts.add(source.pages.sublist(firstPageIndex, boundary));
        firstPageIndex = boundary;
      }
      parts.add(source.pages.sublist(firstPageIndex));

      final archive = Archive();
      Uint8List? preview;
      for (final (index, pages) in parts.indexed) {
        final part = await pdfrx.PdfDocument.createNew(
          sourceName: 'part-${index + 1}.pdf',
        );
        try {
          part.pages = pages;
          final bytes = await part.encodePdf();
          preview ??= await _previewPdf(bytes);
          final name = '${_baseName(input.file.name)}-part-${index + 1}.pdf';
          archive.addFile(ArchiveFile(name, bytes.length, bytes));
        } finally {
          await part.dispose();
        }
      }

      final zipBytes = ZipEncoder().encode(archive);
      return GeneratedOutput(
        name: '${_baseName(input.file.name)}-parts.zip',
        mimeType: 'application/zip',
        bytes: Uint8List.fromList(zipBytes),
        previewBytes: preview,
        previewMimeType: 'image/png',
        summary: 'Split the PDF into ${parts.length} files.',
        originalSizeInBytes: input.bytes.length,
      );
    } finally {
      await source.dispose();
    }
  }

  Future<GeneratedOutput> rotatePdf(
    DocumentSelection input, {
    required int degrees,
  }) async {
    final rotation = switch (degrees) {
      90 => pdfrx.PdfPageRotation.clockwise90,
      180 => pdfrx.PdfPageRotation.clockwise180,
      270 => pdfrx.PdfPageRotation.clockwise270,
      _ => throw ArgumentError.value(degrees, 'degrees'),
    };
    final document = await _openPdf(input.bytes, input.file.name);
    try {
      document.pages = document.pages
          .map((page) => page.rotatedBy(rotation))
          .toList();
      final bytes = await document.encodePdf();
      return GeneratedOutput(
        name: '${_baseName(input.file.name)}-rotated.pdf',
        mimeType: 'application/pdf',
        bytes: bytes,
        previewBytes: await _previewPdf(bytes),
        previewMimeType: 'image/png',
        summary: 'Rotated all ${document.pages.length} pages by $degrees°.',
        originalSizeInBytes: input.bytes.length,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<Uint8List> previewPdfPage(
    DocumentSelection input,
    int pageNumber,
  ) async {
    final pageCount = input.pageCount ?? 0;
    if (pageNumber < 1 || pageNumber > pageCount) {
      throw FormatException('Choose a page from 1 to $pageCount.');
    }

    final document = await _openPdf(input.bytes, input.file.name);
    try {
      return await _renderPagePng(
        document.pages[pageNumber - 1],
        maxWidth: 720,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<GeneratedOutput> signPdf(
    DocumentSelection input, {
    required Uint8List signaturePng,
    required int pageNumber,
    required double leftFraction,
    required double topFraction,
    required double widthFraction,
  }) async {
    final pageCount = input.pageCount ?? 0;
    if (pageNumber < 1 || pageNumber > pageCount) {
      throw FormatException('Choose a page from 1 to $pageCount.');
    }
    if (signaturePng.isEmpty || signaturePng.length > 10 * 1024 * 1024) {
      throw const FormatException('The signature image is empty or too large.');
    }
    final signature = img.decodePng(signaturePng);
    if (signature == null ||
        signature.width > 4096 ||
        signature.height > 2048 ||
        !signature.any((pixel) => pixel.a > 0)) {
      throw const FormatException('Draw a visible signature before continuing.');
    }
    if (pageNumber > input.pageSizes.length) {
      throw const FormatException('The selected page size is unavailable.');
    }
    if (!leftFraction.isFinite ||
        !topFraction.isFinite ||
        !widthFraction.isFinite ||
        widthFraction <= 0 ||
        widthFraction > 0.7 ||
        leftFraction < 0 ||
        topFraction < 0 ||
        leftFraction + widthFraction > 1) {
      throw const FormatException('The signature position is outside the page.');
    }
    final pageSize = input.pageSizes[pageNumber - 1];
    if (pageSize.width <= 0 ||
        pageSize.height <= 0 ||
        !pageSize.width.isFinite ||
        !pageSize.height.isFinite) {
      throw const FormatException('The selected page has invalid dimensions.');
    }
    final heightFraction =
        widthFraction *
        (pageSize.width / pageSize.height) *
        (signature.height / signature.width);
    if (topFraction + heightFraction > 1) {
      throw const FormatException('The signature position is outside the page.');
    }

    final document = await _openPdf(input.bytes, input.file.name);
    try {
      await document.useNativeDocumentHandle((handle) {
        pdfSignature.stampPdfSignature(
          documentHandle: handle,
          signaturePng: signaturePng,
          pageNumber: pageNumber,
          leftFraction: leftFraction,
          topFraction: topFraction,
          widthFraction: widthFraction,
        );
      });
      await document.reloadPages(pageNumbersToReload: [pageNumber]);
      final bytes = await document.encodePdf();
      return GeneratedOutput(
        name: '${_baseName(input.file.name)}-signed.pdf',
        mimeType: 'application/pdf',
        bytes: bytes,
        previewBytes: await _renderPagePng(
          document.pages[pageNumber - 1],
          maxWidth: 720,
        ),
        previewMimeType: 'image/png',
        summary:
            'Added a drawn signature to page $pageNumber. This is a visual '
            'signature, not a certificate-based digital signature.',
        originalSizeInBytes: input.bytes.length,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<GeneratedOutput> compressPdf(
    DocumentSelection input, {
    required int dpi,
    required int quality,
  }) async {
    if (dpi < 72 || dpi > 240) {
      throw RangeError.range(dpi, 72, 240, 'dpi');
    }
    if (quality < 30 || quality > 90) {
      throw RangeError.range(quality, 30, 90, 'quality');
    }

    final source = await _openPdf(input.bytes, input.file.name);
    try {
      final output = pw.Document();
      Uint8List? preview;
      for (final page in source.pages) {
        final jpeg = await _renderPageJpeg(
          page,
          dpi: dpi,
          quality: quality,
        );
        preview ??= jpeg;
        output.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(page.width, page.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(
              pw.MemoryImage(jpeg),
              fit: pw.BoxFit.fill,
            ),
          ),
        );
      }
      final bytes = await output.save();
      if (preview == null) {
        throw const FormatException('This PDF does not contain any pages.');
      }
      return GeneratedOutput(
        name: '${_baseName(input.file.name)}-compressed.pdf',
        mimeType: 'application/pdf',
        bytes: bytes,
        previewBytes: preview,
        previewMimeType: 'image/jpeg',
        summary:
            'Rasterized ${source.pages.length} pages at $dpi DPI. Text selection, '
            'links, and vector content are not preserved.',
        originalSizeInBytes: input.bytes.length,
      );
    } finally {
      await source.dispose();
    }
  }

  Future<pdfrx.PdfDocument> _openPdf(Uint8List bytes, String name) async {
    _initialization ??= pdfrx.pdfrxFlutterInitialize();
    await _initialization;
    return pdfrx.PdfDocument.openData(bytes, sourceName: name);
  }

  Future<Uint8List> _previewPdf(Uint8List bytes) async {
    final document = await _openPdf(bytes, 'preview.pdf');
    try {
      if (document.pages.isEmpty) {
        throw const FormatException('The generated PDF has no pages.');
      }
      return await _renderPagePng(document.pages.first, maxWidth: 720);
    } finally {
      await document.dispose();
    }
  }

  Future<Uint8List> previewPdf(Uint8List bytes) => _previewPdf(bytes);

  Future<Uint8List> _renderPagePng(
    pdfrx.PdfPage page, {
    required int maxWidth,
  }) async {
    final scale = maxWidth / page.width;
    final width = math.max(1, (page.width * scale).round()).toInt();
    final height = math.max(1, (page.height * scale).round()).toInt();
    final rendered = await page.render(
      width: width,
      height: height,
      fullWidth: width.toDouble(),
      fullHeight: height.toDouble(),
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) {
      throw const FormatException('A PDF page could not be rendered.');
    }
    try {
      return Uint8List.fromList(img.encodePng(rendered.createImageNF()));
    } finally {
      rendered.dispose();
    }
  }

  Future<Uint8List> _renderPageJpeg(
    pdfrx.PdfPage page, {
    required int dpi,
    required int quality,
  }) async {
    final scale = math.min(
      dpi / 72,
      3000 / math.max(page.width, page.height),
    );
    final width = math.max(1, (page.width * scale).round()).toInt();
    final height = math.max(1, (page.height * scale).round()).toInt();
    final rendered = await page.render(
      width: width,
      height: height,
      fullWidth: width.toDouble(),
      fullHeight: height.toDouble(),
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) {
      throw const FormatException('A PDF page could not be rendered.');
    }
    try {
      return Uint8List.fromList(
        img.encodeJpg(rendered.createImageNF(), quality: quality),
      );
    } finally {
      rendered.dispose();
    }
  }
}

String _extension(String name) {
  final period = name.lastIndexOf('.');
  return period < 0 ? '' : name.substring(period + 1).toLowerCase();
}

String _baseName(String name) {
  final period = name.lastIndexOf('.');
  return period < 0 ? name : name.substring(0, period);
}
