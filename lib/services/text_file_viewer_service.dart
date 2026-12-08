import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:file_selector/file_selector.dart';
import 'package:html/parser.dart' as html_parser;

enum TextFileFormat {
  json('json', 'JSON', 'application/json', 'public.json'),
  csv('csv', 'CSV', 'text/csv', 'public.comma-separated-values-text'),
  markdown('md', 'Markdown', 'text/markdown', 'net.daringfireball.markdown'),
  html('html', 'HTML', 'text/html', 'public.html');

  const TextFileFormat(
    this.extension,
    this.label,
    this.mimeType,
    this.uniformTypeIdentifier,
  );

  final String extension;
  final String label;
  final String mimeType;
  final String uniformTypeIdentifier;

  static TextFileFormat fromToolId(String toolId) => switch (toolId) {
    'json-viewer' => json,
    'csv-viewer' => csv,
    'markdown-viewer' => markdown,
    'html-viewer' => html,
    _ => throw ArgumentError.value(toolId, 'toolId'),
  };
}

class TextFileDocument {
  const TextFileDocument({
    required this.file,
    required this.format,
    required this.source,
    required this.displayText,
    required this.sizeInBytes,
    this.csvRows,
    this.parseError,
    this.previewHtml,
  });

  final XFile file;
  final TextFileFormat format;
  final String source;
  final String displayText;
  final int sizeInBytes;
  final List<List<String>>? csvRows;
  final String? parseError;
  final String? previewHtml;
}

class TextFileViewerService {
  const TextFileViewerService();

  static const maxFileSizeInBytes = 20 * 1024 * 1024;

  Future<XFile?> pickFile(TextFileFormat format) => openFile(
    acceptedTypeGroups: [
      XTypeGroup(
        label: '${format.label} files',
        extensions: [format.extension],
        mimeTypes: [format.mimeType],
        uniformTypeIdentifiers: [format.uniformTypeIdentifier],
      ),
    ],
  );

  Future<TextFileDocument> readFile(XFile file, TextFileFormat format) async {
    final bytes = await file.readAsBytes();
    if (bytes.length > maxFileSizeInBytes) {
      throw const FormatException(
        'Files larger than 20 MB are not supported by this viewer.',
      );
    }

    final source = utf8.decode(bytes).replaceFirst('\uFEFF', '');
    if (format == TextFileFormat.json) {
      try {
        final value = jsonDecode(source);
        return TextFileDocument(
          file: file,
          format: format,
          source: source,
          displayText: const JsonEncoder.withIndent('  ').convert(value),
          sizeInBytes: bytes.length,
        );
      } on FormatException catch (error) {
        return TextFileDocument(
          file: file,
          format: format,
          source: source,
          displayText: source,
          sizeInBytes: bytes.length,
          parseError: 'Invalid JSON: ${error.message}',
        );
      }
    }

    if (format == TextFileFormat.csv) {
      try {
        return TextFileDocument(
          file: file,
          format: format,
          source: source,
          displayText: source,
          sizeInBytes: bytes.length,
          csvRows: parseCsv(source),
        );
      } on FormatException catch (error) {
        return TextFileDocument(
          file: file,
          format: format,
          source: source,
          displayText: source,
          sizeInBytes: bytes.length,
          csvRows: const [],
          parseError: 'Invalid CSV: ${error.message}',
        );
      }
    }

    return TextFileDocument(
      file: file,
      format: format,
      source: source,
      displayText: source,
      sizeInBytes: bytes.length,
      previewHtml: format == TextFileFormat.html
          ? sanitizeHtmlForPreview(source)
          : null,
    );
  }

  static String sanitizeHtmlForPreview(String source) {
    final document = html_parser.parse(source);
    document
        .querySelectorAll(
          'script, style, iframe, object, embed, link, meta, base, img, '
          'picture, source, video, audio, track, form, input, button, select, '
          'option, textarea, svg, math',
        )
        .toList()
        .forEach((element) => element.remove());

    for (final element in document.querySelectorAll('*')) {
      for (final attribute in element.attributes.keys.toList()) {
        final name = attribute.toString().toLowerCase();
        final value = element.attributes[attribute] ?? '';
        if (name.startsWith('on') ||
            const {
              'src',
              'srcset',
              'poster',
              'background',
              'action',
              'formaction',
              'data',
              'xlink:href',
            }.contains(name)) {
          element.attributes.remove(attribute);
        } else if (name == 'href' && !value.startsWith('#')) {
          element.attributes.remove(attribute);
        } else if (name == 'style') {
          final safeStyle = value.replaceAll(
            RegExp(r'url\s*\([^)]*\)', caseSensitive: false),
            '',
          );
          if (RegExp(
            r'expression\s*\(|@import|-moz-binding',
            caseSensitive: false,
          ).hasMatch(safeStyle)) {
            element.attributes.remove(attribute);
          } else {
            element.attributes[attribute] = safeStyle;
          }
        }
      }
    }

    return document.body?.innerHtml ?? '';
  }

  static List<List<String>> parseCsv(String source) {
    if (source.isEmpty) return const [];

    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var justClosedQuote = false;
    var lastWasRowBreak = false;

    void finishField() {
      row.add(field.toString());
      field.clear();
      justClosedQuote = false;
    }

    void finishRow() {
      finishField();
      rows.add(row);
      row = [];
    }

    for (var index = 0; index < source.length; index++) {
      final character = source[index];
      if (inQuotes) {
        lastWasRowBreak = false;
        if (character == '"') {
          if (index + 1 < source.length && source[index + 1] == '"') {
            field.write('"');
            index++;
          } else {
            inQuotes = false;
            justClosedQuote = true;
          }
        } else {
          field.write(character);
        }
        continue;
      }

      if (character != '\r' && character != '\n') {
        lastWasRowBreak = false;
      }
      if (justClosedQuote) {
        if (character == ',') {
          finishField();
          continue;
        }
        if (character == '\r' || character == '\n') {
          finishRow();
          lastWasRowBreak = true;
          if (character == '\r' &&
              index + 1 < source.length &&
              source[index + 1] == '\n') {
            index++;
          }
          continue;
        }
        if (character == ' ' || character == '\t') continue;
        throw const FormatException('Unexpected text after a quoted field.');
      }

      if (character == '"') {
        if (field.length != 0) {
          throw const FormatException(
            'A quoted field must begin with a quotation mark.',
          );
        }
        inQuotes = true;
      } else if (character == ',') {
        finishField();
      } else if (character == '\r' || character == '\n') {
        finishRow();
        lastWasRowBreak = true;
        if (character == '\r' &&
            index + 1 < source.length &&
            source[index + 1] == '\n') {
          index++;
        }
      } else {
        field.write(character);
      }
    }

    if (inQuotes) {
      throw const FormatException('A quoted field was not closed.');
    }
    if (field.length > 0 || row.isNotEmpty || !lastWasRowBreak) {
      finishField();
      rows.add(row);
    }
    return rows;
  }
}
