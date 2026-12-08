import 'package:material_ui/material_ui.dart';
import 'package:flutter_html/flutter_html.dart' as html_view;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart'
    as markdown_view;

import '../models/tool.dart';
import '../services/text_file_viewer_service.dart';

const _viewerInk = Color(0xFF20221D);
const _viewerMuted = Color(0xFF777A72);
const _viewerPaper = Color(0xFFF7F7F2);
const _viewerBorder = Color(0xFFE9E9E1);

class TextFileViewerSheet extends StatefulWidget {
  const TextFileViewerSheet({
    required this.tool,
    this.viewerService,
    super.key,
  });

  final ToolDefinition tool;
  final TextFileViewerService? viewerService;

  @override
  State<TextFileViewerSheet> createState() => _TextFileViewerSheetState();
}

class _TextFileViewerSheetState extends State<TextFileViewerSheet> {
  late final TextFileViewerService _viewerService =
      widget.viewerService ?? TextFileViewerService();
  late final TextFileFormat _format = TextFileFormat.fromToolId(widget.tool.id);
  TextFileDocument? _document;
  bool _busy = false;
  bool _showSource = false;
  String? _error;
  int _csvPage = 0;

  Future<void> _chooseFile() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await _viewerService.pickFile(_format);
      if (file == null) return;
      final document = await _viewerService.readFile(file, _format);
      if (!mounted) return;
      setState(() {
        _document = document;
        _csvPage = 0;
        _showSource = false;
      });
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final document = _document;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD8D9D1),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: widget.tool.accent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(widget.tool.icon, color: _viewerInk),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.tool.name,
                        style: const TextStyle(
                          color: _viewerInk,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.tool.description,
                        style: const TextStyle(
                          color: _viewerMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              _format == TextFileFormat.html
                  ? 'Preview HTML as a static page. Scripts and remote resources are disabled.'
                  : _format == TextFileFormat.markdown
                  ? 'Preview Markdown as formatted content. Images and links stay offline.'
                  : 'Choose a local .${_format.extension} file to view it on this device.',
              style: const TextStyle(
                color: _viewerMuted,
                fontSize: 12,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 13),
            if (document != null) ...[
              _buildFileInfo(document),
              const SizedBox(height: 12),
              if (document.parseError != null)
                _ViewerNotice(message: document.parseError!),
              if (_format == TextFileFormat.html) ...[
                const SizedBox(height: 10),
                const _ViewerNotice(
                  message:
                      'Scripts, forms, frames, images, and remote assets are omitted. Links do not open.',
                ),
              ],
              const SizedBox(height: 10),
              if (_format == TextFileFormat.csv)
                _buildCsv(document)
              else if (_format == TextFileFormat.markdown ||
                  _format == TextFileFormat.html)
                _buildPreview(document)
              else
                _buildText(document.displayText),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              _ViewerNotice(message: _error!, isError: true),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _chooseFile,
              style: FilledButton.styleFrom(
                backgroundColor: _viewerInk,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.folder_open_rounded),
              label: Text(
                _busy
                    ? 'Opening file...'
                    : document == null
                    ? 'Choose .${_format.extension} file'
                    : 'Choose another file',
              ),
            ),
            const SizedBox(height: 9),
            const Text(
              'Files stay on your device. This viewer does not edit or upload them. Maximum file size: 20 MB.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _viewerMuted, fontSize: 10, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileInfo(TextFileDocument document) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _viewerBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.insert_drive_file_outlined, color: _viewerMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              document.file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _viewerInk,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _formatBytes(document.sizeInBytes),
            style: const TextStyle(color: _viewerMuted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _buildText(String source) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 370),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _viewerPaper,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _viewerBorder),
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          source.isEmpty ? '(empty file)' : source,
          style: const TextStyle(
            color: _viewerInk,
            fontFamily: 'monospace',
            fontSize: 11,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(TextFileDocument document) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Preview'),
              selected: !_showSource,
              onSelected: (_) => setState(() => _showSource = false),
            ),
            ChoiceChip(
              label: const Text('Source'),
              selected: _showSource,
              onSelected: (_) => setState(() => _showSource = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_showSource)
          _buildText(document.source)
        else if (_format == TextFileFormat.markdown)
          _buildMarkdown(document.displayText)
        else
          _buildHtml(document.previewHtml ?? ''),
      ],
    );
  }

  Widget _buildMarkdown(String source) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 370),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _viewerBorder),
      ),
      child: SingleChildScrollView(
        child: markdown_view.MarkdownBody(
          data: source.isEmpty ? '(empty file)' : source,
          selectable: true,
          imageBuilder: (uri, title, alt) => Text(
            '[Image omitted${alt == null || alt.isEmpty ? '' : ': $alt'}]',
            style: const TextStyle(color: _viewerMuted, fontSize: 11),
          ),
        ),
      ),
    );
  }

  Widget _buildHtml(String source) {
    if (source.trim().isEmpty) {
      return const _ViewerNotice(
        message: 'No safe HTML content is available to preview.',
      );
    }

    return Container(
      constraints: const BoxConstraints(maxHeight: 370),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _viewerBorder),
      ),
      child: SingleChildScrollView(
        child: html_view.Html(
          data: source,
          shrinkWrap: true,
          style: {
            'body': html_view.Style(
              color: _viewerInk,
              fontSize: html_view.FontSize(14),
            ),
          },
        ),
      ),
    );
  }

  Widget _buildCsv(TextFileDocument document) {
    final rows = document.csvRows ?? const <List<String>>[];
    if (rows.isEmpty) {
      return const _ViewerNotice(message: 'This CSV file has no rows.');
    }

    final columnCount = rows.fold<int>(
      0,
      (count, row) => row.length > count ? row.length : count,
    );
    final dataRowCount = rows.length - 1;
    const pageSize = 100;
    final pageCount = dataRowCount == 0
        ? 1
        : (dataRowCount + pageSize - 1) ~/ pageSize;
    final currentPage = _csvPage.clamp(0, pageCount - 1).toInt();
    final startIndex = 1 + currentPage * pageSize;
    final endIndex = (startIndex + pageSize).clamp(1, rows.length).toInt();
    final visibleRows = rows.sublist(startIndex, endIndex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${rows.length} rows · $columnCount columns'
          '${dataRowCount > pageSize ? ' · showing 100 data rows per page' : ''}',
          style: const TextStyle(
            color: _viewerMuted,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(maxHeight: 330),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: _viewerBorder),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              child: DataTable(
                columns: [
                  for (var index = 0; index < columnCount; index++)
                    DataColumn(
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          index < rows.first.length &&
                                  rows.first[index].isNotEmpty
                              ? rows.first[index]
                              : 'Column ${index + 1}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _viewerInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
                rows: [
                  for (final row in visibleRows)
                    DataRow(
                      cells: [
                        for (var index = 0; index < columnCount; index++)
                          DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 180),
                              child: Text(
                                index < row.length ? row[index] : '',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _viewerMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        if (pageCount > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Previous CSV page',
                onPressed: currentPage == 0
                    ? null
                    : () => setState(() => _csvPage = currentPage - 1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text(
                'Page ${currentPage + 1} of $pageCount',
                style: const TextStyle(color: _viewerMuted, fontSize: 11),
              ),
              IconButton(
                tooltip: 'Next CSV page',
                onPressed: currentPage + 1 >= pageCount
                    ? null
                    : () => setState(() => _csvPage = currentPage + 1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
      ],
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _ViewerNotice extends StatelessWidget {
  const _ViewerNotice({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFEEE9) : const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: isError ? const Color(0xFF9B3D2D) : _viewerInk,
          fontSize: 11,
          height: 1.4,
        ),
      ),
    );
  }
}
