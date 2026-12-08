import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:useful_tools/models/tool.dart';
import 'package:useful_tools/services/document_tool_service.dart';
import 'package:useful_tools/services/generated_output.dart';
import 'package:useful_tools/services/local_file_service.dart';
import 'package:useful_tools/widgets/document_workflow_sheet.dart';

class _SigningDocumentService extends DocumentToolService {
  _SigningDocumentService({
    required this.file,
    required this.selection,
    required this.output,
  });

  final XFile file;
  final DocumentSelection selection;
  final GeneratedOutput output;
  int? signedPageNumber;
  double? signedLeftFraction;

  @override
  Future<List<XFile>> pickFiles({
    required String extension,
    required bool allowMultiple,
  }) async => [file];

  @override
  Future<DocumentSelection> inspect(XFile file) async => selection;

  @override
  Future<Uint8List> previewPdfPage(
    DocumentSelection input,
    int pageNumber,
  ) async => selection.previewBytes!;

  @override
  Future<GeneratedOutput> signPdf(
    DocumentSelection input, {
    required Uint8List signaturePng,
    required int pageNumber,
    required double leftFraction,
    required double topFraction,
    required double widthFraction,
  }) async {
    signedPageNumber = pageNumber;
    signedLeftFraction = leftFraction;
    return output;
  }
}

void main() {
  testWidgets('draws, places, and previews a signature on a selected page', (
    tester,
  ) async {
    final previewImage = img.Image(width: 80, height: 110);
    img.fill(previewImage, color: img.ColorRgb8(255, 255, 255));
    final previewBytes = Uint8List.fromList(img.encodePng(previewImage));
    final pdfBytes = Uint8List.fromList([37, 80, 68, 70]);
    final file = XFile.fromData(
      pdfBytes,
      name: 'agreement.pdf',
      path: 'agreement.pdf',
      mimeType: 'application/pdf',
    );
    final selection = DocumentSelection(
      file: file,
      bytes: pdfBytes,
      summary: 'PDF · 2 pages',
      pageCount: 2,
      pageSizes: const [
        DocumentPageSize(width: 600, height: 800),
        DocumentPageSize(width: 800, height: 600),
      ],
      previewBytes: previewBytes,
    );
    final output = GeneratedOutput(
      name: 'agreement-signed.pdf',
      mimeType: 'application/pdf',
      bytes: Uint8List.fromList([37, 80, 68, 70]),
      previewBytes: previewBytes,
      previewMimeType: 'image/png',
      summary: 'Added a drawn signature to page 2.',
    );
    final documentService = _SigningDocumentService(
      file: file,
      selection: selection,
      output: output,
    );
    final signTool = toolCatalog.singleWhere((tool) => tool.id == 'sign-pdf');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentWorkflowSheet(
            tool: signTool,
            fileService: LocalFileService(),
            documentService: documentService,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose a PDF file'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 of 2'), findsOneWidget);

    await tester.ensureVisible(find.text('Draw signature'));
    await tester.tap(find.text('Draw signature'));
    await tester.pumpAndSettle();
    expect(find.text('Draw your signature'), findsOneWidget);

    final canvas = tester.getRect(
      find.byKey(const ValueKey('signature-canvas')),
    );
    await tester.dragFrom(
      canvas.topLeft + const Offset(20, 40),
      const Offset(140, 8),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
      isNotNull,
    );
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Draw your signature'), findsNothing);

    final placement = find.byKey(const ValueKey('signature-placement'));
    await tester.ensureVisible(placement);
    final originalPlacementLeft = tester.getTopLeft(placement).dx;
    await tester.drag(placement, const Offset(-35, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(placement).dx, lessThan(originalPlacementLeft));

    await tester.ensureVisible(find.text('Preview signed PDF'));
    await tester.tap(find.text('Preview signed PDF'));
    await tester.pumpAndSettle();

    expect(documentService.signedPageNumber, 2);
    expect(documentService.signedLeftFraction, lessThan(0.35));
    expect(find.text('agreement-signed.pdf'), findsOneWidget);
    expect(
      find.textContaining('Added a drawn signature to page 2'),
      findsOneWidget,
    );
  });
}
