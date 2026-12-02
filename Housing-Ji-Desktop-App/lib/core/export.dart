import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../platform.dart';
import 'app_state.dart';
import 'report_data.dart';

/// Builds Excel, CSV and PDF files of a report and hands them to the share sheet (phone) or the Save dialog (Windows).
class Exporter {
  static String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');

  static Future<File> _file(String name) async {
    final dir = await getTemporaryDirectory();
    return File(p.join(dir.path, name));
  }

  static String _name(ReportTable t) => t.title.split(' · ').first;
  static String _base(ReportTable t) => '${_safe(AppState.instance.orgName)}_${_safe(_name(t))}';

  static Future<String?> excel(ReportTable t) async {
    final ex = Excel.createExcel();
    final clean = _name(t).replaceAll(RegExp(r'[\[\]*?:/\\]'), ' ').trim();
    final sh = ex[clean.length > 28 ? clean.substring(0, 28) : clean];
    sh.appendRow([TextCellValue('${AppState.instance.orgName} - ${t.title}')]);
    sh.appendRow([for (final h in t.headers) TextCellValue(h)]);
    for (final r in t.rows) {
      sh.appendRow([for (final c in r) TextCellValue(c)]);
    }
    if (t.notes.isNotEmpty) sh.appendRow([TextCellValue('')]);
    for (final n in t.notes) {
      sh.appendRow([TextCellValue(n)]);
    }
    ex.delete('Sheet1');
    final bytes = ex.encode();
    if (bytes == null) throw Exception('Could not create the Excel file');
    final f = await _file('${_base(t)}.xlsx');
    await f.writeAsBytes(bytes, flush: true);
    return shareFile(f.path);
  }

  static String _csvCell(String s) => '"${s.replaceAll('"', '""')}"';

  static Future<String?> csv(ReportTable t) async {
    final b = StringBuffer('﻿')..writeln(t.headers.map(_csvCell).join(','));
    for (final r in t.rows) {
      b.writeln(r.map(_csvCell).join(','));
    }
    for (final n in t.notes) {
      b.writeln(_csvCell(n));
    }
    final f = await _file('${_base(t)}.csv');
    await f.writeAsBytes(utf8.encode(b.toString()), flush: true);
    return shareFile(f.path);
  }

  /// The built-in PDF font has no rupee sign.
  static String _latin(String s) => s.replaceAll('₹', 'Rs.');

  static Future<String?> pdf(ReportTable t) async {
    final doc = pw.Document(title: t.title, author: AppState.instance.orgName);
    final wide = t.headers.length > 5;
    doc.addPage(pw.MultiPage(
      pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      header: (c) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(_latin(AppState.instance.orgName), style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
        pw.Text(_latin(t.title), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
      ]),
      footer: (c) => pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('Housing-Ji · page ${c.pageNumber}/${c.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600))),
      build: (c) => [
        if (t.rows.isNotEmpty)
          pw.TableHelper.fromTextArray(
            headers: [for (final h in t.headers) _latin(h)],
            data: [for (final r in t.rows) [for (final x in r) _latin(x)]],
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0047CC)),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            cellPadding: const pw.EdgeInsets.all(4),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF2F6FD)),
          )
        else
          pw.Text('No records in this period.'),
        pw.SizedBox(height: 10),
        for (final n in t.notes) pw.Text(_latin(n), style: const pw.TextStyle(fontSize: 9)),
      ],
    ));
    final f = await _file('${_base(t)}.pdf');
    await f.writeAsBytes(await doc.save(), flush: true);
    return shareFile(f.path);
  }
}
