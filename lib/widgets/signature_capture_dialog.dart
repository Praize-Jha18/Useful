import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

class SignatureCaptureDialog extends StatefulWidget {
  const SignatureCaptureDialog({super.key});

  @override
  State<SignatureCaptureDialog> createState() => _SignatureCaptureDialogState();
}

class _SignatureCaptureDialogState extends State<SignatureCaptureDialog> {
  static const _exportSize = Size(1200, 400);
  final _canvasKey = GlobalKey();
  final List<List<Offset>> _strokes = [];
  String? _error;

  Offset _normalizedPosition(Offset globalPosition) {
    final renderBox = _canvasKey.currentContext?.findRenderObject();
    if (renderBox is! RenderBox || renderBox.size.isEmpty) {
      return Offset.zero;
    }
    final local = renderBox.globalToLocal(globalPosition);
    return Offset(
      (local.dx / renderBox.size.width).clamp(0, 1).toDouble(),
      (local.dy / renderBox.size.height).clamp(0, 1).toDouble(),
    );
  }

  Future<void> _saveSignature() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _SignaturePainter(_strokes).paint(canvas, _exportSize);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      _exportSize.width.toInt(),
      _exportSize.height.toInt(),
    );
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('The signature image could not be created.');
      }
      if (!mounted) return;
      Navigator.of(context)
          .pop(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Draw your signature',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 5),
            const Text(
              'Sign using your finger, stylus, or mouse. This creates a visible mark, not a certificate-based digital signature.',
              style: TextStyle(fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 160,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFE9E9E1)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: GestureDetector(
                  key: _canvasKey,
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (details) {
                    setState(() {
                      _error = null;
                      _strokes.add([
                        _normalizedPosition(details.globalPosition),
                      ]);
                    });
                  },
                  onPanUpdate: (details) {
                    if (_strokes.isEmpty) return;
                    setState(
                      () => _strokes.last.add(
                        _normalizedPosition(details.globalPosition),
                      ),
                    );
                  },
                  child: CustomPaint(
                    key: const ValueKey('signature-canvas'),
                    painter: _SignaturePainter(_strokes),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Your signature will keep a transparent background.',
              style: TextStyle(fontSize: 11),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(_strokes.removeLast),
                  child: const Text('Undo'),
                ),
                TextButton(
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(_strokes.clear),
                  child: const Text('Clear'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: _strokes.isEmpty ? null : _saveSignature,
                  child: const Text('Use signature'),
                ),
              ],
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF171914)
      ..strokeWidth = size.width / 140
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(
          Offset(stroke.first.dx * size.width, stroke.first.dy * size.height),
          paint.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        paint.style = PaintingStyle.stroke;
        continue;
      }

      final path = Path()
        ..moveTo(stroke.first.dx * size.width, stroke.first.dy * size.height);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx * size.width, point.dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SignaturePainter oldDelegate) => true;
}
