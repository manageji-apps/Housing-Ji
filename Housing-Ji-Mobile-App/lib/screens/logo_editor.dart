import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';


/// Lets the user choose a picture from the gallery (the original size; the editor frames and shrinks it).
Future<Uint8List?> pickLogoRaw() async {
  final x = await ImagePicker().pickImage(source: ImageSource.gallery);
  return x == null ? null : x.readAsBytes();
}

/// Lets the admin zoom and move the picked picture inside a square frame (pinch, mouse wheel or the slider; drag to move)
/// and returns the framed result as a small base64 PNG, or null when cancelled.
Future<String?> editLogo(BuildContext context, Uint8List bytes) =>
    Navigator.push<String>(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => LogoEditorScreen(bytes: bytes)));

class LogoEditorScreen extends StatefulWidget {
  final Uint8List bytes;
  const LogoEditorScreen({super.key, required this.bytes});
  @override
  State<LogoEditorScreen> createState() => _LogoEditorScreenState();
}

class _LogoEditorScreenState extends State<LogoEditorScreen> {
  static const double _min = 0.3, _max = 5;
  final _frame = GlobalKey();
  double _scale = 1, _startScale = 1;
  Offset _off = Offset.zero, _startOff = Offset.zero, _startFocal = Offset.zero;
  bool _busy = false;

  void _zoomBy(double f) => setState(() => _scale = (_scale * f).clamp(_min, _max));

  Future<void> _use() async {
    setState(() => _busy = true);
    try {
      final boundary = _frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final side = boundary.size.width;
      // small enough to sync through the spreadsheet (a cell holds about 50,000 characters)
      for (final px in [160.0, 128.0, 96.0, 64.0]) {
        final img = await boundary.toImage(pixelRatio: px / side);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) continue;
        final b64 = base64Encode(data.buffer.asUint8List());
        if (b64.length <= 40000 || px == 64) {
          if (mounted) Navigator.pop(context, b64);
          return;
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not prepare the logo. Try another picture.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Church logo')),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final side = (box.maxWidth - 40).clamp(160.0, 340.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              const Text('Drag to move the picture and pinch, scroll or use the slider to make it bigger or smaller. What you see in the frame is the logo.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13)),
              const SizedBox(height: 16),
              Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  color: const Color(0xFFE9EDF5),
                  borderRadius: BorderRadius.circular(side / 5),
                  border: Border.all(color: cs.primary, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(side / 5 - 2),
                  child: Listener(
                    onPointerSignal: (e) {
                      if (e is PointerScrollEvent) _zoomBy(e.scrollDelta.dy < 0 ? 1.1 : 1 / 1.1);
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onScaleStart: (d) {
                        _startScale = _scale;
                        _startOff = _off;
                        _startFocal = d.localFocalPoint;
                      },
                      onScaleUpdate: (d) => setState(() {
                        _scale = (_startScale * d.scale).clamp(_min, _max);
                        _off = _startOff + (d.localFocalPoint - _startFocal);
                      }),
                      child: RepaintBoundary(
                        key: _frame,
                        child: SizedBox(
                          width: side,
                          height: side,
                          child: ClipRect(
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..translate(_off.dx, _off.dy)
                                ..scale(_scale),
                              child: Image.memory(widget.bytes, width: side, height: side, fit: BoxFit.contain, gaplessPlayback: true),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                IconButton(tooltip: 'Smaller', onPressed: () => _zoomBy(1 / 1.15), icon: const Icon(Icons.zoom_out)),
                Expanded(child: Slider(value: _scale, min: _min, max: _max, onChanged: (v) => setState(() => _scale = v))),
                IconButton(tooltip: 'Bigger', onPressed: () => _zoomBy(1.15), icon: const Icon(Icons.zoom_in)),
              ]),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(onPressed: () => setState(() { _scale = 1; _off = Offset.zero; }), icon: const Icon(Icons.restart_alt), label: const Text('Reset')),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel'))),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(onPressed: _busy ? null : _use, child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Use this logo'))),
              ]),
            ]),
          );
        }),
      ),
    );
  }
}
