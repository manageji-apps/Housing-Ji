import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// The phone's share sheet (WhatsApp, e-mail, Drive ...). The Windows app has its own version of this file.
Future<void> shareText(String text) => Share.share(text);

/// Opens the share sheet for a file. Returns the path (the phone cannot tell where the user saved it).
Future<String?> shareFile(String path) async {
  await Share.shareXFiles([XFile(path)]);
  return path;
}

Future<void> openUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Lets the user choose a logo image; returns it as a small base64 string (<= 160 px) or null.
Future<String?> pickLogoBase64() async {
  final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 160, maxHeight: 160, imageQuality: 70);
  if (x == null) return null;
  return base64Encode(await x.readAsBytes());
}

bool get isDesktop => Platform.isWindows;
