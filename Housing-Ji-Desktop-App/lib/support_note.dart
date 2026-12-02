import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where to get technical support or app customization (Help & Support and the first-time setup screen).
class SupportNote extends StatelessWidget {
  final String appName;
  const SupportNote({super.key, required this.appName});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget line(IconData i, String t, String url) => InkWell(
          onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [Icon(i, size: 18, color: cs.primary), const SizedBox(width: 10), Expanded(child: Text(t, style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)))]),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('For technical support or app customization contact ManageJi.', style: TextStyle(fontWeight: FontWeight.w700, height: 1.35)),
        const SizedBox(height: 4),
        const Text('Need extra features, your own name or branding, help with the spreadsheet setup, or a custom app for your organization? We are happy to help.', style: TextStyle(fontSize: 13, height: 1.4)),
        const SizedBox(height: 6),
        line(Icons.mail_outline, 'info@manageji.com', 'mailto:info@manageji.com?subject=${Uri.encodeComponent('$appName support or customization')}'),
        line(Icons.phone_outlined, '+91 866 744 64 68', 'tel:+918667446468'),
        line(Icons.public, 'manageji.com', 'https://manageji.com/'),
        const Text('Monday - Friday, 9:00 AM - 5:00 PM', style: TextStyle(fontSize: 12.5)),
      ]),
    );
  }
}
