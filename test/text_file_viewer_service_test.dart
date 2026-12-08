import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:useful_tools/services/text_file_viewer_service.dart';

XFile _textFile(String name, String content) => XFile.fromData(
  Uint8List.fromList(utf8.encode(content)),
  name: name,
  path: name,
);

void main() {
  const service = TextFileViewerService();

  test(
    'formats valid JSON and reports invalid JSON without hiding source',
    () async {
      final valid = await service.readFile(
        _textFile('data.json', '{"name":"Useful","enabled":true}'),
        TextFileFormat.json,
      );
      expect(valid.displayText, '{\n  "name": "Useful",\n  "enabled": true\n}');
      expect(valid.parseError, isNull);

      final invalid = await service.readFile(
        _textFile('bad.json', '{"name":'),
        TextFileFormat.json,
      );
      expect(invalid.displayText, '{"name":');
      expect(invalid.parseError, startsWith('Invalid JSON:'));
    },
  );

  test('parses quoted CSV fields and embedded newlines', () async {
    final document = await service.readFile(
      _textFile(
        'people.csv',
        'name,note\r\nAda,"Hello, ""world"""\r\nGrace,"line 1\nline 2"\r\n',
      ),
      TextFileFormat.csv,
    );

    expect(document.parseError, isNull);
    expect(document.csvRows, [
      ['name', 'note'],
      ['Ada', 'Hello, "world"'],
      ['Grace', 'line 1\nline 2'],
    ]);
  });

  test('malformed CSV keeps the source visible with an error', () async {
    final document = await service.readFile(
      _textFile('broken.csv', 'name,note\nAda,"unfinished'),
      TextFileFormat.csv,
    );

    expect(document.displayText, 'name,note\nAda,"unfinished');
    expect(document.csvRows, isEmpty);
    expect(document.parseError, startsWith('Invalid CSV:'));
  });

  test('keeps Markdown and HTML source text available', () async {
    const markdown = '# Notes\n\n- One\n- Two';
    const html =
        '<script>alert(1)</script><h1 style="color: red">Title</h1>';

    final markdownDocument = await service.readFile(
      _textFile('notes.md', markdown),
      TextFileFormat.markdown,
    );
    final htmlDocument = await service.readFile(
      _textFile('page.html', html),
      TextFileFormat.html,
    );

    expect(markdownDocument.displayText, markdown);
    expect(htmlDocument.displayText, html);
    expect(htmlDocument.previewHtml, contains('<h1'));
    expect(htmlDocument.previewHtml, contains('color: red'));
    expect(htmlDocument.previewHtml, isNot(contains('<script')));
  });

  test('removes active HTML and remote resources from the static preview', () {
    const html = '''
      <h1 onclick="run()">Page</h1>
      <a href="https://example.com">Remote link</a>
      <img src="https://example.com/image.png">
      <iframe src="https://example.com/embed"></iframe>
      <p style="background-image: url(https://example.com/bg.png); color: red">
        Safe text
      </p>
    ''';

    final preview = TextFileViewerService.sanitizeHtmlForPreview(html);

    expect(preview, contains('<h1>Page</h1>'));
    expect(preview, contains('Remote link'));
    expect(preview, contains('color: red'));
    expect(preview, isNot(contains('onclick')));
    expect(preview, isNot(contains('example.com')));
    expect(preview, isNot(contains('<img')));
    expect(preview, isNot(contains('<iframe')));
  });
}
