import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/document_tool_service.dart';
import '../services/saved_output.dart';

class SavedOutputPreviewSheet extends StatefulWidget {
  const SavedOutputPreviewSheet({
    required this.output,
    required this.onDownloadAgain,
    required this.onShare,
    super.key,
  });

  final SavedOutput output;
  final Future<void> Function() onDownloadAgain;
  final Future<void> Function() onShare;

  @override
  State<SavedOutputPreviewSheet> createState() =>
      _SavedOutputPreviewSheetState();
}

class _SavedOutputPreviewSheetState extends State<SavedOutputPreviewSheet> {
  late Future<_SavedOutputPreview> _preview = _loadPreview();

  Future<_SavedOutputPreview> _loadPreview() async {
    final name = widget.output.file.name;
    final extension = name.contains('.')
        ? name.split('.').last.toLowerCase()
        : '';
    const imageExtensions = {'bmp', 'gif', 'jpeg', 'jpg', 'png', 'webp'};

    if (imageExtensions.contains(extension)) {
      final bytes = await widget.output.file.readAsBytes();
      if (bytes.isEmpty) {
        throw const FormatException('This image file is empty.');
      }
      return _SavedOutputPreview(imageBytes: bytes);
    }

    if (extension == 'pdf') {
      final bytes = await widget.output.file.readAsBytes();
      if (bytes.isEmpty) {
        throw const FormatException('This PDF file is empty.');
      }
      return _SavedOutputPreview(
        imageBytes: await DocumentToolService().previewPdf(bytes),
        caption: 'First page preview',
      );
    }

    if (extension == 'docx') {
      final selection = await DocumentToolService().inspect(widget.output.file);
      return _SavedOutputPreview(
        text: selection.previewText ?? 'No selectable text was found.',
      );
    }

    if (extension == 'zip') {
      final bytes = await widget.output.file.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      final entries = archive.files
          .where((file) => file.isFile)
          .map((file) => file.name)
          .toList();
      return _SavedOutputPreview(entries: entries);
    }

    return const _SavedOutputPreview(
      message: 'A preview is not available for this file type.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final output = widget.output;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SingleChildScrollView(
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
              const SizedBox(height: 17),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'File preview',
                      style: TextStyle(
                        color: Color(0xFF20221D),
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close preview',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                output.file.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF20221D),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${_formatBytes(output.sizeInBytes)} · ${_formatDate(output.modifiedAt)}',
                style: const TextStyle(color: Color(0xFF777A72), fontSize: 11),
              ),
              const SizedBox(height: 14),
              FutureBuilder<_SavedOutputPreview>(
                future: _preview,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const SizedBox(
                      height: 220,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return _PreviewMessage(
                      message: 'Could not preview this file: ${snapshot.error}',
                      action: TextButton(
                        onPressed: () {
                          setState(() => _preview = _loadPreview());
                        },
                        child: const Text('Try again'),
                      ),
                    );
                  }
                  return _buildPreview(snapshot.data!);
                },
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: kIsWeb ? widget.onDownloadAgain : widget.onShare,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF20221D),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(
                  kIsWeb ? Icons.download_rounded : Icons.ios_share_rounded,
                ),
                label: Text(kIsWeb ? 'Download again' : 'Share or open'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(_SavedOutputPreview preview) {
    if (preview.imageBytes != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (preview.caption != null) ...[
            Text(
              preview.caption!,
              style: const TextStyle(
                color: Color(0xFF777A72),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 7),
          ],
          Container(
            height: 330,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F7F2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: InteractiveViewer(
                minScale: 0.6,
                maxScale: 4,
                child: Image.memory(
                  preview.imageBytes!,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.broken_image_outlined,
                    color: Color(0xFF777A72),
                    size: 36,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (preview.text != null) {
      return Container(
        constraints: const BoxConstraints(maxHeight: 300),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: SingleChildScrollView(
          child: SelectableText(
            preview.text!,
            style: const TextStyle(
              color: Color(0xFF20221D),
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
      );
    }

    if (preview.entries != null) {
      if (preview.entries!.isEmpty) {
        return const _PreviewMessage(message: 'This ZIP archive is empty.');
      }
      return Container(
        constraints: const BoxConstraints(maxHeight: 300),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: preview.entries!.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) => ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.insert_drive_file_outlined,
              color: Color(0xFF777A72),
            ),
            title: Text(
              preview.entries![index],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF20221D), fontSize: 12),
            ),
          ),
        ),
      );
    }

    return _PreviewMessage(
      message: preview.message ?? 'No preview is available for this file.',
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$month/$day/${local.year}';
  }
}

class _SavedOutputPreview {
  const _SavedOutputPreview({
    this.imageBytes,
    this.text,
    this.entries,
    this.caption,
    this.message,
  });

  final Uint8List? imageBytes;
  final String? text;
  final List<String>? entries;
  final String? caption;
  final String? message;
}

class _PreviewMessage extends StatelessWidget {
  const _PreviewMessage({required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.insert_drive_file_outlined,
            color: Color(0xFF777A72),
            size: 30,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF777A72), fontSize: 12),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}
