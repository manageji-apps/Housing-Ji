import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import 'widgets.dart';

/// Windows replacements for the phone's share sheet.
/// - text (invitations, receipts, announcements, invite code) is copied to the clipboard, ready to paste into WhatsApp, e-mail ...
/// - files (Excel, PDF, CSV, backups) are saved where the user chooses with the Windows "Save as" dialog.

Future<void> shareText(String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  final c = navKey.currentContext;
  if (c != null && c.mounted) toast(c, 'Copied to the clipboard. Paste it into WhatsApp, e-mail or a message.');
}

/// Lets the user pick where to save [path]. Returns the saved path (null if cancelled).
Future<String?> shareFile(String path) async {
  final name = p.basename(path);
  final ext = p.extension(name).replaceFirst('.', '');
  final dest = await FilePicker.platform.saveFile(
    dialogTitle: 'Save $name',
    fileName: name,
    type: ext.isEmpty ? FileType.any : FileType.custom,
    allowedExtensions: ext.isEmpty ? null : [ext],
  );
  if (dest == null) return null;
  final target = p.extension(dest).isEmpty && ext.isNotEmpty ? '$dest.$ext' : dest;
  await File(path).copy(target);
  final c = navKey.currentContext;
  if (c != null && c.mounted) toast(c, 'Saved to $target');
  return target;
}

Future<void> openUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Lets the user choose a logo image; returns it as a small base64 PNG (<= 160 px) or null.
Future<String?> pickLogoBase64() async {
  final pick = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
  final raw = pick?.files.single.bytes;
  if (raw == null) return null;
  final codec = await ui.instantiateImageCodec(raw, targetWidth: 160);
  final img = (await codec.getNextFrame()).image;
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  if (png == null) return null;
  return base64Encode(png.buffer.asUint8List());
}

bool get isDesktop => true;
