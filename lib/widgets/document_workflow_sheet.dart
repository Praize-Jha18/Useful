import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/tool.dart';
import '../services/document_tool_service.dart';
import '../services/generated_output.dart';
import '../services/local_file_service.dart';
import '../services/saved_output.dart';
import 'signature_capture_dialog.dart';

const _documentInk = Color(0xFF20221D);
const _documentMuted = Color(0xFF777A72);
const _documentLime = Color(0xFFD8F27A);
const _documentBorder = Color(0xFFE9E9E1);

class DocumentWorkflowSheet extends StatefulWidget {
  const DocumentWorkflowSheet({
    required this.tool,
    required this.fileService,
    this.documentService,
    super.key,
  });

  final ToolDefinition tool;
  final LocalFileService fileService;
  final DocumentToolService? documentService;

  @override
  State<DocumentWorkflowSheet> createState() => _DocumentWorkflowSheetState();
}

class _DocumentWorkflowSheetState extends State<DocumentWorkflowSheet> {
  late final DocumentToolService _documentService =
      widget.documentService ?? DocumentToolService();
  final _splitAfterController = TextEditingController();
  List<DocumentSelection> _inputs = [];
  GeneratedOutput? _generated;
  SavedOutput? _saved;
  Uint8List? _signaturePng;
  Uint8List? _signaturePagePreview;
  bool _busy = false;
  int _rotationDegrees = 90;
  int _compressionDpi = 150;
  int _compressionQuality = 65;
  int _signaturePageNumber = 1;
  double _signatureLeftFraction = 0.35;
  double _signatureTopFraction = 0.75;
  static const _signatureWidthFraction = 0.3;
  static const _signatureAspectRatio = 3.0;
  String? _error;

  String get _extension => widget.tool.id == 'word-to-pdf' ? 'docx' : 'pdf';
  bool get _multipleFiles => widget.tool.id == 'merge-pdfs';
  int get _inputSize =>
      _inputs.fold(0, (total, input) => total + input.bytes.length);

  @override
  void dispose() {
    _splitAfterController.dispose();
    super.dispose();
  }

  Future<void> _chooseFiles() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final files = await _documentService.pickFiles(
        extension: _extension,
        allowMultiple: _multipleFiles,
      );
      if (files.isEmpty) return;
      final selections = <DocumentSelection>[];
      for (final file in files) {
        selections.add(await _documentService.inspect(file));
      }
      if (!mounted) return;
      setState(() {
        _inputs = selections;
        _generated = null;
        _saved = null;
        _signaturePng = null;
        _signaturePageNumber = 1;
        _signatureLeftFraction = 0.35;
        _signatureTopFraction = selections.first.pageSizes.isEmpty
            ? 0.75
            : _clampSignatureTop(0.75, selections.first.pageSizes.first);
        _signaturePagePreview = selections.first.previewBytes;
      });
    } on Exception catch (error) {
      if (mounted) setState(() => _error = _friendlyDocumentError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double _clampSignatureTop(double top, DocumentPageSize pageSize) {
    final signatureHeight =
        _signatureWidthFraction *
        (pageSize.width / pageSize.height) /
        _signatureAspectRatio;
    final maxTop = (1 - signatureHeight).clamp(0, 1).toDouble();
    return top.clamp(0, maxTop).toDouble();
  }

  Future<void> _previewOutput() async {
    if (_busy || _inputs.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final output = switch (widget.tool.id) {
        'pdf-to-word' => await _documentService.pdfToWord(_inputs.first),
        'word-to-pdf' => await _documentService.wordToPdf(_inputs.first),
        'pdf-to-images' => await _documentService.pdfToImages(_inputs.first),
        'merge-pdfs' => await _documentService.mergePdfs(_inputs),
        'split-pdf' => await _documentService.splitPdf(
          _inputs.first,
          splitAfterPages: _parseSplitPages(),
        ),
        'rotate-pdf' => await _documentService.rotatePdf(
          _inputs.first,
          degrees: _rotationDegrees,
        ),
        'sign-pdf' => await _documentService.signPdf(
          _inputs.first,
          signaturePng: _signaturePng!,
          pageNumber: _signaturePageNumber,
          leftFraction: _signatureLeftFraction,
          topFraction: _signatureTopFraction,
          widthFraction: _signatureWidthFraction,
        ),
        'pdf-compressor' => await _documentService.compressPdf(
          _inputs.first,
          dpi: _compressionDpi,
          quality: _compressionQuality,
        ),
        _ => throw StateError('Unsupported document tool: ${widget.tool.id}'),
      };
      if (mounted) setState(() => _generated = output);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = _friendlyDocumentError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _captureSignature() async {
    final signature = await showDialog<Uint8List>(
      context: context,
      builder: (context) => const SignatureCaptureDialog(),
    );
    if (signature != null && mounted) {
      setState(() {
        _signaturePng = signature;
        _generated = null;
        _saved = null;
      });
    }
  }

  Future<void> _selectSignaturePage(int pageNumber) async {
    if (_busy || _inputs.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final preview = await _documentService.previewPdfPage(
        _inputs.first,
        pageNumber,
      );
      if (mounted) {
        setState(() {
          _signaturePageNumber = pageNumber;
          _signaturePagePreview = preview;
          if (pageNumber <= _inputs.first.pageSizes.length) {
            _signatureTopFraction = _clampSignatureTop(
              _signatureTopFraction,
              _inputs.first.pageSizes[pageNumber - 1],
            );
          }
        });
      }
    } on Exception catch (error) {
      if (mounted) setState(() => _error = _friendlyDocumentError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<int> _parseSplitPages() {
    final value = _splitAfterController.text.trim();
    if (value.isEmpty) {
      throw const FormatException(
        'Enter the page numbers after which to split, separated by commas.',
      );
    }
    final pages = <int>[];
    for (final part in value.split(',')) {
      final page = int.tryParse(part.trim());
      if (page == null) {
        throw const FormatException(
          'Use comma-separated page numbers, for example 2, 5.',
        );
      }
      pages.add(page);
    }
    return pages;
  }

  Future<void> _saveOutput() async {
    final generated = _generated;
    if (_busy || generated == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await widget.fileService.saveOutput(
        generated.bytes,
        name: generated.name,
        mimeType: generated.mimeType,
      );
      if (mounted) setState(() => _saved = saved);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = _friendlyDocumentError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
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
            const SizedBox(height: 23),
            _buildHeader(),
            const SizedBox(height: 20),
            if (_saved != null)
              _buildSaved()
            else if (_generated != null)
              _buildResultReview(_generated!)
            else ...[
              if (_inputs.isEmpty)
                _buildPickerPrompt()
              else ...[
                Text(
                  '${_inputs.length} ${_inputs.length == 1 ? 'file' : 'files'}'
                  ' · ${_formatBytes(_inputSize)} total',
                  style: const TextStyle(
                    color: _documentMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                ..._inputs.map(_buildInputCard),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _chooseFiles,
                    icon: const Icon(Icons.edit_rounded, size: 17),
                    label: Text(
                      _multipleFiles
                          ? 'Change selected PDFs'
                          : 'Choose a different file',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _buildOperationSettings(),
              ],
              if (_multipleFiles && _inputs.length == 1) ...[
                const SizedBox(height: 8),
                const Text(
                  'Select at least two PDFs to merge.',
                  style: TextStyle(color: _documentMuted, fontSize: 11),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                _DocumentErrorBanner(message: _error!),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : _inputs.isEmpty
                    ? _chooseFiles
                    : widget.tool.id == 'sign-pdf' && kIsWeb
                    ? null
                    : widget.tool.id == 'sign-pdf' && _signaturePng == null
                    ? null
                    : _multipleFiles && _inputs.length < 2
                    ? null
                    : _previewOutput,
                style: FilledButton.styleFrom(
                  backgroundColor: _documentInk,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(53),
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
                    : Icon(
                        _inputs.isEmpty
                            ? Icons.attach_file_rounded
                            : Icons.preview_rounded,
                      ),
                label: Text(
                  _busy
                      ? 'Working on it...'
                      : _inputs.isEmpty
                      ? _multipleFiles
                            ? 'Choose PDF files'
                            : 'Choose a ${_extension.toUpperCase()} file'
                      : widget.tool.id == 'sign-pdf'
                      ? 'Preview signed PDF'
                      : 'Preview result',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Files stay on your device. Nothing is uploaded.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _documentMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(
            color: widget.tool.accent,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(widget.tool.icon, color: _documentInk),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.tool.name,
                style: const TextStyle(
                  color: _documentInk,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                widget.tool.description,
                style: const TextStyle(color: _documentMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPickerPrompt() {
    final description = _multipleFiles
        ? 'Select two or more PDFs. They will be merged in selection order.'
        : 'Choose a file to inspect its size, type, and page preview first.';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _documentBorder),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.description_outlined,
            size: 32,
            color: _documentMuted,
          ),
          const SizedBox(height: 10),
          Text(
            _multipleFiles ? 'Start with your PDFs' : 'Select a document',
            style: const TextStyle(
              color: _documentInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _documentMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildInputCard(DocumentSelection input) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _documentBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.description_outlined,
                size: 20,
                color: _documentMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  input.file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _documentInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _formatBytes(input.bytes.length),
                style: const TextStyle(color: _documentMuted, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            input.summary,
            style: const TextStyle(color: _documentMuted, fontSize: 11),
          ),
          if (input.previewBytes != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                input.previewBytes!,
                height: 190,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const SizedBox(
                  height: 70,
                  child: Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
          ] else if (input.previewText != null) ...[
            const SizedBox(height: 10),
            _PreviewText(text: input.previewText!),
          ],
        ],
      ),
    );
  }

  Widget _buildOperationSettings() {
    final id = widget.tool.id;
    if (id == 'sign-pdf') return _buildSignatureSettings();
    if (id == 'split-pdf') {
      return TextField(
        controller: _splitAfterController,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Split after page(s)',
          hintText: 'For example: 2, 5',
          helperText: 'Creates one PDF part at each listed page boundary.',
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );
    }
    if (id == 'rotate-pdf') {
      return _choiceSetting(
        label: 'ROTATE ALL PAGES',
        values: const [90, 180, 270],
        selected: _rotationDegrees,
        onSelected: (value) => setState(() => _rotationDegrees = value),
        suffix: '°',
      );
    }
    if (id == 'pdf-compressor') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _choiceSetting(
            label: 'RENDER RESOLUTION',
            values: const [96, 144, 200],
            selected: _compressionDpi,
            onSelected: (value) => setState(() => _compressionDpi = value),
            suffix: ' DPI',
          ),
          const SizedBox(height: 12),
          Text(
            'JPEG quality: $_compressionQuality%',
            style: const TextStyle(
              color: _documentInk,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          Slider(
            value: _compressionQuality.toDouble(),
            min: 30,
            max: 90,
            divisions: 12,
            activeColor: _documentInk,
            onChanged: (value) =>
                setState(() => _compressionQuality = value.round()),
          ),
        ],
      );
    }
    return Text(
      switch (id) {
        'pdf-to-word' => 'Selectable text only. Layout and images may change; scanned pages need OCR.',
        'word-to-pdf' => 'Local conversion keeps supported text and tables. Embedded images and complex layout may be omitted.',
        'pdf-to-images' => 'Exports each page as a PNG in one ZIP archive.',
        'pdf-compressor' => 'Compression rasterizes pages. Text selection, links, and vector content will be removed.',
        _ => 'Review the selected files before starting.',
      },
      style: const TextStyle(color: _documentMuted, fontSize: 11, height: 1.4),
    );
  }

  Widget _buildSignatureSettings() {
    final input = _inputs.first;
    final pageCount = input.pageCount ?? 1;
    final pageSize = _signaturePageNumber <= input.pageSizes.length
        ? input.pageSizes[_signaturePageNumber - 1]
        : null;
    final signature = _signaturePng;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'SIGNATURE',
          style: TextStyle(
            color: _documentMuted,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: .7,
          ),
        ),
        const SizedBox(height: 8),
        if (kIsWeb)
          const _DocumentErrorBanner(
            message: 'PDF signing is available in the installed mobile or desktop app, not the web version.',
          ),
        OutlinedButton.icon(
          onPressed: kIsWeb ? null : _captureSignature,
          icon: const Icon(Icons.draw_rounded),
          label: Text(signature == null ? 'Draw signature' : 'Draw again'),
        ),
        if (signature != null) ...[
          const SizedBox(height: 8),
          Container(
            height: 74,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _documentBorder),
            ),
            child: Image.memory(signature, fit: BoxFit.contain),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Previous page',
              onPressed: _busy || _signaturePageNumber <= 1
                  ? null
                  : () => _selectSignaturePage(_signaturePageNumber - 1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Text(
              'Page $_signaturePageNumber of $pageCount',
              style: const TextStyle(
                color: _documentInk,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            IconButton(
              tooltip: 'Next page',
              onPressed: _busy || _signaturePageNumber >= pageCount
                  ? null
                  : () => _selectSignaturePage(_signaturePageNumber + 1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        if (signature != null &&
            pageSize != null &&
            _signaturePagePreview != null) ...[
          const SizedBox(height: 4),
          const Text(
            'Drag the signature to position it on this page.',
            style: TextStyle(color: _documentMuted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          _SignaturePlacementPreview(
            pagePreview: _signaturePagePreview!,
            signature: signature,
            pageAspectRatio: pageSize.width / pageSize.height,
            signatureAspectRatio: _signatureAspectRatio,
            leftFraction: _signatureLeftFraction,
            topFraction: _signatureTopFraction,
            widthFraction: _signatureWidthFraction,
            onPositionChanged: (left, top) {
              setState(() {
                _signatureLeftFraction = left;
                _signatureTopFraction = top;
              });
            },
          ),
        ],
        if (signature == null) ...[
          const SizedBox(height: 6),
          const Text(
            'Draw a signature to enable placement and preview.',
            style: TextStyle(color: _documentMuted, fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _choiceSetting({
    required String label,
    required List<int> values,
    required int selected,
    required ValueChanged<int> onSelected,
    required String suffix,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _documentMuted,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: .7,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: values.map((value) {
            return ChoiceChip(
              label: Text('$value$suffix'),
              selected: selected == value,
              onSelected: (_) => onSelected(value),
              showCheckmark: false,
              selectedColor: _documentLime,
              backgroundColor: Colors.white,
              side: const BorderSide(color: _documentBorder),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildResultReview(GeneratedOutput output) {
    final originalSize = output.originalSizeInBytes;
    final difference = originalSize == null || originalSize == 0
        ? null
        : ((originalSize - output.bytes.length) / originalSize * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _documentBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                output.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _documentInk,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${_formatBytes(output.bytes.length)} · ${output.summary}',
                style: const TextStyle(
                  color: _documentMuted,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
              if (difference != null &&
                  (widget.tool.id == 'pdf-compressor' ||
                      widget.tool.id == 'compress-image')) ...[
                const SizedBox(height: 6),
                Text(
                  difference >= 0
                      ? 'About $difference% smaller'
                      : 'About ${difference.abs()}% larger',
                  style: const TextStyle(
                    color: _documentInk,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              if (output.previewBytes != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    output.previewBytes!,
                    height: 230,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox(
                          height: 70,
                          child: Center(
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                  ),
                ),
              ],
              if (output.previewText != null) ...[
                const SizedBox(height: 12),
                _PreviewText(text: output.previewText!),
              ],
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _DocumentErrorBanner(message: _error!),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _saveOutput,
          style: FilledButton.styleFrom(
            backgroundColor: _documentInk,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(51),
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
              : const Icon(Icons.download_rounded),
          label: Text(
            _busy
                ? 'Saving...'
                : kIsWeb
                ? 'Download result'
                : 'Save result',
          ),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _generated = null;
                  _error = null;
                }),
          child: const Text('Change settings or files'),
        ),
      ],
    );
  }

  Widget _buildSaved() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _documentBorder),
      ),
      child: Column(
        children: [
          const CircleAvatar(
            backgroundColor: _documentLime,
            child: Icon(Icons.check_rounded, color: _documentInk),
          ),
          const SizedBox(height: 10),
          const Text(
            'Ready',
            style: TextStyle(
              color: _documentInk,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '${_saved!.file.name} · ${_formatBytes(_saved!.sizeInBytes)}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _documentMuted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Text(
            kIsWeb
                ? 'Your browser has downloaded the file.'
                : 'The file is available in My Files.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _documentMuted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: _documentInk,
              foregroundColor: Colors.white,
            ),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

class _SignaturePlacementPreview extends StatefulWidget {
  const _SignaturePlacementPreview({
    required this.pagePreview,
    required this.signature,
    required this.pageAspectRatio,
    required this.signatureAspectRatio,
    required this.leftFraction,
    required this.topFraction,
    required this.widthFraction,
    required this.onPositionChanged,
  });

  final Uint8List pagePreview;
  final Uint8List signature;
  final double pageAspectRatio;
  final double signatureAspectRatio;
  final double leftFraction;
  final double topFraction;
  final double widthFraction;
  final void Function(double left, double top) onPositionChanged;

  @override
  State<_SignaturePlacementPreview> createState() =>
      _SignaturePlacementPreviewState();
}

class _SignaturePlacementPreviewState
    extends State<_SignaturePlacementPreview> {
  int? _activePointer;
  Offset? _lastGlobalPosition;

  void _handlePointerDown(PointerDownEvent event) {
    _activePointer = event.pointer;
    _lastGlobalPosition = event.position;
  }

  void _handlePointerMove(
    PointerMoveEvent event, {
    required double width,
    required double height,
    required double signatureHeightFraction,
  }) {
    final previous = _lastGlobalPosition;
    if (_activePointer != event.pointer ||
        previous == null ||
        width <= 0 ||
        height <= 0) {
      return;
    }

    _lastGlobalPosition = event.position;
    final delta = event.position - previous;
    widget.onPositionChanged(
      (widget.leftFraction + delta.dx / width)
          .clamp(0, 1 - widget.widthFraction)
          .toDouble(),
      (widget.topFraction + delta.dy / height)
          .clamp(0, 1 - signatureHeightFraction)
          .toDouble(),
    );
  }

  void _handlePointerEnd(int pointer) {
    if (_activePointer != pointer) return;
    _activePointer = null;
    _lastGlobalPosition = null;
  }

  @override
  Widget build(BuildContext context) {
    final heightFraction =
        widget.widthFraction *
        widget.pageAspectRatio /
        widget.signatureAspectRatio;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: AspectRatio(
          aspectRatio: widget.pageAspectRatio,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = constraints.maxHeight;
              return ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(widget.pagePreview, fit: BoxFit.fill),
                    Positioned(
                      left: widget.leftFraction * width,
                      top: widget.topFraction * height,
                      width: widget.widthFraction * width,
                      height: heightFraction * height,
                      child: Semantics(
                        label: 'Signature position; drag to move',
                        child: Listener(
                          key: const ValueKey('signature-placement'),
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: _handlePointerDown,
                          onPointerMove: (event) => _handlePointerMove(
                            event,
                            width: width,
                            height: height,
                            signatureHeightFraction: heightFraction,
                          ),
                          onPointerUp: (event) =>
                              _handlePointerEnd(event.pointer),
                          onPointerCancel: (event) =>
                              _handlePointerEnd(event.pointer),
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: const Color(0xFF5A7430),
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            padding: const EdgeInsets.all(2),
                            child: Image.memory(
                              widget.signature,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PreviewText extends StatelessWidget {
  const _PreviewText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 180),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          text,
          style: const TextStyle(
            color: _documentInk,
            fontSize: 11,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}

class _DocumentErrorBanner extends StatelessWidget {
  const _DocumentErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9E5),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFF9D3A2D)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFF78291F), fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _friendlyDocumentError(Object error) {
  if (error is FormatException) return error.message;
  return error.toString().replaceFirst(
    RegExp(r'^(?:Exception: |Bad state: )'),
    '',
  );
}
