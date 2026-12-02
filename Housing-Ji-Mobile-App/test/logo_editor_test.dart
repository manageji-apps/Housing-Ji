import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housing_ji/screens/logo_editor.dart';

Future<Uint8List> _picture() async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, 600, 300), Paint()..color = const Color(0xFF3F7DE6));
  c.drawCircle(const Offset(300, 150), 100, Paint()..color = const Color(0xFFFF8A3D));
  final img = await rec.endRecording().toImage(600, 300);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  testWidgets('logo editor: zoom with the slider and get a small PNG back', (t) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    final bytes = (await t.runAsync(_picture))!;
    String? result;
    var done = false;
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => Scaffold(body: Center(child: ElevatedButton(onPressed: () async { result = await editLogo(c, bytes); done = true; }, child: const Text('open'))))),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Use this logo'), findsOneWidget);
    // make the picture bigger and use it
    await t.tap(find.byTooltip('Bigger'));
    await t.pump();
    await t.runAsync(() async {
      await t.tap(find.text('Use this logo'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await t.pumpAndSettle();
    expect(done, isTrue);
    expect(result, isNotNull);
    final png = base64Decode(result!);
    expect(png.sublist(1, 4), [0x50, 0x4E, 0x47]); // a PNG
    expect(result!.length, lessThan(40001)); // fits a spreadsheet cell
  });

  testWidgets('logo editor: cancel returns nothing', (t) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    final bytes = (await t.runAsync(_picture))!;
    String? result = 'unset';
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => Scaffold(body: Center(child: ElevatedButton(onPressed: () async { result = await editLogo(c, bytes); }, child: const Text('open'))))),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(result, isNull);
  });
}
