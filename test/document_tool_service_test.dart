import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cross_file/cross_file.dart';
import 'package:docs_gee/docs_gee.dart' as docs;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:useful_tools/services/document_tool_service.dart';

Future<Uint8List> _makePdf(List<String> pageTexts) async {
  final document = pw.Document();
  for (final text in pageTexts) {
    document.addPage(
      pw.Page(
        pageFormat: pdf.PdfPageFormat.a4,
        build: (_) => pw.Center(child: pw.Text(text)),
      ),
    );
  }
  return document.save();
}

Future<DocumentSelection> _inspectPdf(
  DocumentToolService service,
  Uint8List bytes, {
  String name = 'sample.pdf',
}) {
  return service.inspect(
    XFile.fromData(bytes, name: name, path: name, mimeType: 'application/pdf'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = DocumentToolService();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (methodCall) async {
            if (methodCall.method == 'getTemporaryDirectory') return '/tmp';
            throw MissingPluginException('No mock for ${methodCall.method}');
          },
        );
  });

  test('extracts selectable PDF text into a DOCX preview', () async {
    final input = await _inspectPdf(
      service,
      await _makePdf(['Editable local text']),
    );

    final output = await service.pdfToWord(input);

    expect(output.name, 'sample.docx');
    expect(output.previewText, contains('Editable local text'));
    expect(output.summary, contains('layout'));
  });

  test('converts DOCX text to a PDF with a page preview', () async {
    final document = docs.DocxDocument(
      paragraphs: [docs.DocxParagraph.text('Word document text')],
    );
    final bytes = docs.DocxGenerator().generate(document);
    final input = await service.inspect(
      XFile.fromData(
        bytes,
        name: 'notes.docx',
        path: 'notes.docx',
        mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ),
    );

    final output = await service.wordToPdf(input);

    expect(output.name, 'notes.pdf');
    expect(output.mimeType, 'application/pdf');
    expect(output.previewBytes, isNotEmpty);
    expect(output.summary, contains('may be omitted'));
  });

  test('merges source PDFs without rasterizing their pages', () async {
    final first = await _inspectPdf(
      service,
      await _makePdf(['First source']),
      name: 'first.pdf',
    );
    final second = await _inspectPdf(
      service,
      await _makePdf(['Second source']),
      name: 'second.pdf',
    );

    final output = await service.mergePdfs([first, second]);
    final merged = await _inspectPdf(service, output.bytes, name: output.name);

    expect(merged.pageCount, 2);
    expect(output.previewBytes, isNotEmpty);
  });

  test('exports all PDF pages as PNG files in a ZIP', () async {
    final input = await _inspectPdf(
      service,
      await _makePdf(['Page one', 'Page two']),
    );

    final output = await service.pdfToImages(input);
    final archive = ZipDecoder().decodeBytes(output.bytes);

    expect(archive.files.map((file) => file.name), [
      'page-001.png',
      'page-002.png',
    ]);
    expect(output.previewBytes, isNotEmpty);
  });

  test('splits PDFs after requested page boundaries', () async {
    final input = await _inspectPdf(
      service,
      await _makePdf(['One', 'Two', 'Three']),
    );

    final output = await service.splitPdf(input, splitAfterPages: [1, 2]);
    final archive = ZipDecoder().decodeBytes(output.bytes);

    expect(archive.files, hasLength(3));
    expect(output.summary, contains('3 files'));
  });

  test('rotates pages while preserving the number of pages', () async {
    final input = await _inspectPdf(
      service,
      await _makePdf(['Page one', 'Page two']),
    );

    final output = await service.rotatePdf(input, degrees: 90);
    final rotated = await _inspectPdf(service, output.bytes, name: output.name);

    expect(rotated.pageCount, 2);
    expect(output.summary, contains('90°'));
  });

  test('adds a drawn signature without rasterizing page text', () async {
    final input = await _inspectPdf(
      service,
      await _makePdf(['Searchable text stays in the signed PDF']),
    );
    final signature = img.Image(width: 60, height: 20, numChannels: 4);
    img.fill(signature, color: img.ColorRgba8(0, 0, 0, 0));
    img.drawLine(
      signature,
      x1: 2,
      y1: 16,
      x2: 57,
      y2: 5,
      color: img.ColorRgba8(20, 20, 20, 255),
      thickness: 3,
    );

    final output = await service.signPdf(
      input,
      signaturePng: Uint8List.fromList(img.encodePng(signature)),
      pageNumber: 1,
      leftFraction: 0.3,
      topFraction: 0.7,
      widthFraction: 0.3,
    );
    final signed = await _inspectPdf(service, output.bytes, name: output.name);

    expect(output.name, 'sample-signed.pdf');
    expect(output.mimeType, 'application/pdf');
    expect(output.previewBytes, isNotEmpty);
    expect(output.summary, contains('visual signature'));
    expect(signed.pageCount, 1);
    expect(
      signed.previewText,
      contains('Searchable text stays in the signed PDF'),
    );
    final originalPreview = img.decodePng(input.previewBytes!)!;
    final signedPreview = img.decodePng(output.previewBytes!)!;
    final originalDarkPixels = originalPreview
        .where((pixel) => pixel.r < 80 && pixel.g < 80 && pixel.b < 80)
        .length;
    final signedDarkPixels = signedPreview
        .where((pixel) => pixel.r < 80 && pixel.g < 80 && pixel.b < 80)
        .length;
    expect(signedDarkPixels, greaterThan(originalDarkPixels));
  });

  test('compresses PDF pages with an explicit rasterization warning', () async {
    final input = await _inspectPdf(
      service,
      await _makePdf(['Compressed text']),
    );

    final output = await service.compressPdf(input, dpi: 96, quality: 55);
    final compressed = await _inspectPdf(
      service,
      output.bytes,
      name: output.name,
    );

    expect(compressed.pageCount, 1);
    expect(output.previewBytes, isNotEmpty);
    expect(output.summary, contains('Text selection'));
  });

  test('rejects image-only PDFs that need OCR', () async {
    final input = await _inspectPdf(service, await _makePdf(['']));

    await expectLater(
      service.pdfToWord(input),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects split points outside the PDF page range', () async {
    final input = await _inspectPdf(service, await _makePdf(['Only page']));

    await expectLater(
      service.splitPdf(input, splitAfterPages: [1]),
      throwsA(isA<FormatException>()),
    );
  });
}
