import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:useful_tools/main.dart';
import 'package:useful_tools/models/tool.dart';
import 'package:useful_tools/services/generated_output.dart';
import 'package:useful_tools/services/local_file_service.dart';

class _TestFileService extends LocalFileService {
  _TestFileService({this.selectedImage, this.outputs = const []});

  final XFile? selectedImage;
  final List<SavedOutput> outputs;
  int saveCalls = 0;
  int downloadAgainCalls = 0;

  @override
  Future<List<SavedOutput>> listOutputs() async => outputs;

  @override
  Future<XFile?> pickImage() async => selectedImage;

  @override
  Future<ImageProperties> inspectImageBytes(Uint8List bytes) async {
    final image = img.decodeImage(bytes)!;
    return ImageProperties(
      width: image.width,
      height: image.height,
      format: 'PNG',
    );
  }

  @override
  Future<GeneratedOutput> compressImage({
    required XFile input,
    required int quality,
    required int maxDimension,
  }) async {
    final source = img.decodeImage(await input.readAsBytes())!;
    final bytes = Uint8List.fromList(img.encodeJpg(source, quality: quality));
    return GeneratedOutput(
      name: 'preview.jpg',
      mimeType: 'image/jpeg',
      bytes: bytes,
      previewBytes: bytes,
      previewMimeType: 'image/jpeg',
      summary: 'JPEG · ${source.width} × ${source.height}px',
      originalSizeInBytes: bytes.length,
    );
  }

  @override
  Future<SavedOutput> saveOutput(
    Uint8List bytes, {
    required String name,
    required String mimeType,
  }) async {
    saveCalls++;
    return SavedOutput(
      file: XFile.fromData(bytes, name: name, path: name, mimeType: mimeType),
      sizeInBytes: bytes.length,
      modifiedAt: DateTime.now(),
    );
  }

  @override
  Future<void> downloadAgain(SavedOutput output) async {
    downloadAgainCalls++;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows tool catalog and saved tools navigation', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: ToolboxHomePage(fileService: _TestFileService())),
    );
    await tester.pumpAndSettle();

    expect(find.text('useful'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Compress image'),
      320,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Compress image'), findsOneWidget);
    expect(find.text('Image to PDF'), findsOneWidget);

    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();

    expect(find.text('Your go-tos.'), findsOneWidget);
    expect(find.text('Nothing saved yet'), findsOneWidget);
  });

  testWidgets('word counter updates counts as text is entered', (tester) async {
    final tool = toolCatalog.singleWhere((tool) => tool.id == 'word-counter');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ToolWorkflowSheet(tool: tool, fileService: _TestFileService()),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'One two three');
    await tester.pump();

    expect(find.text('3'), findsOneWidget);
    expect(find.text('Words'), findsOneWidget);
  });

  testWidgets('selected image preview uses in-memory bytes', (tester) async {
    final image = img.Image(width: 2, height: 2, numChannels: 3);
    final file = XFile.fromData(
      Uint8List.fromList(img.encodePng(image)),
      name: 'tiny.png',
      path: 'tiny.png',
      mimeType: 'image/png',
    );
    final tool = toolCatalog.singleWhere((tool) => tool.id == 'compress-image');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ToolWorkflowSheet(
            tool: tool,
            fileService: _TestFileService(selectedImage: file),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose an image'));
    await tester.pumpAndSettle();

    final imageWidget = tester.widget<Image>(find.byType(Image));
    expect(imageWidget.image, isA<MemoryImage>());
    expect(find.text('tiny.png'), findsOneWidget);
    expect(find.textContaining('2 × 2px'), findsOneWidget);
  });

  testWidgets('reviews an image result before saving it', (tester) async {
    final image = img.Image(width: 2, height: 2, numChannels: 3);
    final file = XFile.fromData(
      Uint8List.fromList(img.encodePng(image)),
      name: 'tiny.png',
      path: 'tiny.png',
      mimeType: 'image/png',
    );
    final fileService = _TestFileService(selectedImage: file);
    final tool = toolCatalog.singleWhere((tool) => tool.id == 'compress-image');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ToolWorkflowSheet(tool: tool, fileService: fileService),
        ),
      ),
    );
    await tester.tap(find.text('Choose an image'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Preview compressed image'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview compressed image'));
    await tester.pumpAndSettle();

    expect(find.text('Review the result before saving it.'), findsOneWidget);
    expect(find.text('Save result'), findsOneWidget);
    expect(fileService.saveCalls, 0);

    await tester.tap(find.text('Save result'));
    await tester.pumpAndSettle();

    expect(fileService.saveCalls, 1);
    expect(find.text('All done!'), findsOneWidget);
  });

  testWidgets('custom QR background appears in the preview and PNG', (
    tester,
  ) async {
    final tool = toolCatalog.singleWhere((tool) => tool.id == 'qr-maker');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ToolWorkflowSheet(tool: tool, fileService: _TestFileService()),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).first, 'https://example.com');
    await tester.pump();
    expect(
      find.textContaining('high contrast so scanners can read it'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('qr-background-custom')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '#BDE7D0');
    await tester.pump();
    await tester.tap(find.text('Use color'));
    await tester.pumpAndSettle();

    final qrView = tester.widget<QrImageView>(find.byType(QrImageView));
    const background = Color(0xFFBDE7D0);
    expect(qrView.backgroundColor, background);
    expect(qrView.eyeStyle.color, Colors.black);
    expect(qrView.dataModuleStyle.color, Colors.black);

    await tester.ensureVisible(find.text('Preview QR code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview QR code'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    expect(find.text('Review the result before saving it.'), findsOneWidget);
    final previewImage = tester.widget<Image>(find.byType(Image).first);
    final previewBytes = (previewImage.image as MemoryImage).bytes;
    final containsBackgroundColor = img
        .decodePng(previewBytes)!
        .any(
          (pixel) =>
              pixel.r.toInt() == 0xBD &&
              pixel.g.toInt() == 0xE7 &&
              pixel.b.toInt() == 0xD0,
        );

    expect(containsBackgroundColor, isTrue);
  });

  testWidgets('My Files opens a preview for a saved image', (tester) async {
    final image = img.Image(width: 3, height: 2, numChannels: 3);
    img.fill(image, color: img.ColorRgb8(80, 120, 160));
    final bytes = Uint8List.fromList(img.encodePng(image));
    final savedOutput = SavedOutput(
      file: XFile.fromData(
        bytes,
        name: 'saved-image.png',
        path: 'saved-image.png',
        mimeType: 'image/png',
      ),
      sizeInBytes: bytes.length,
      modifiedAt: DateTime(2026, 12, 8),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ToolboxHomePage(
          fileService: _TestFileService(outputs: [savedOutput]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My files'));
    await tester.pumpAndSettle();

    expect(find.text('saved-image.png'), findsOneWidget);
    await tester.tap(find.byTooltip('Preview saved-image.png'));
    await tester.pumpAndSettle();

    expect(find.text('File preview'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Share or open'), findsOneWidget);
  });

  testWidgets('Developer & code category opens the JSON viewer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ToolboxHomePage(fileService: _TestFileService())),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Developer & code'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Developer & code'));
    await tester.pumpAndSettle();

    for (final name in [
      'JSON viewer',
      'CSV viewer',
      'Markdown viewer',
      'HTML viewer',
    ]) {
      expect(find.text(name), findsOneWidget);
    }

    await tester.tap(find.text('JSON viewer'));
    await tester.pumpAndSettle();
    expect(find.text('Choose .json file'), findsOneWidget);
    expect(find.textContaining('Files stay on your device.'), findsOneWidget);
  });
}
