import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_html/flutter_html.dart' as html_view;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart'
    as markdown_view;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:useful_tools/models/tool.dart';
import 'package:useful_tools/services/text_file_viewer_service.dart';
import 'package:useful_tools/widgets/text_file_viewer_sheet.dart';

class _SingleFileViewerService extends TextFileViewerService {
  _SingleFileViewerService(this.file);

  final XFile file;

  @override
  Future<XFile?> pickFile(TextFileFormat format) async => file;
}

XFile _textFile(String name, String content) => XFile.fromData(
  Uint8List.fromList(utf8.encode(content)),
  name: name,
  path: name,
);

Future<void> _openViewer(
  WidgetTester tester, {
  required String toolId,
  required XFile file,
}) async {
  final tool = toolCatalog.firstWhere((candidate) => candidate.id == toolId);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TextFileViewerSheet(
          tool: tool,
          viewerService: _SingleFileViewerService(file),
        ),
      ),
    ),
  );
  await tester.tap(
    find.text(
      'Choose .${toolId.split('-').first == 'markdown' ? 'md' : 'html'} file',
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Markdown opens as a rendered preview and has a source toggle', (
    tester,
  ) async {
    await _openViewer(
      tester,
      toolId: 'markdown-viewer',
      file: _textFile(
        'notes.md',
        '# Readable heading\n\n**Emphasized text**\n\n'
            '![Remote image](https://example.com/image.png)',
      ),
    );

    expect(find.byType(markdown_view.MarkdownBody), findsOneWidget);
    expect(find.text('[Image omitted: Remote image]'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();
    expect(find.byType(markdown_view.MarkdownBody), findsNothing);
    expect(
      find.text(
        '# Readable heading\n\n**Emphasized text**\n\n'
        '![Remote image](https://example.com/image.png)',
      ),
      findsOneWidget,
    );
  });

  testWidgets('HTML opens as a rendered preview and has a source toggle', (
    tester,
  ) async {
    await _openViewer(
      tester,
      toolId: 'html-viewer',
      file: _textFile('page.html', '<h1>Rendered page</h1><p>Preview text</p>'),
    );

    expect(find.byType(html_view.Html), findsOneWidget);
    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();
    expect(find.byType(html_view.Html), findsNothing);
    expect(
      find.text('<h1>Rendered page</h1><p>Preview text</p>'),
      findsOneWidget,
    );
  });
}
