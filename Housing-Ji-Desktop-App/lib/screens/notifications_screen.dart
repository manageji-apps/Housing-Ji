import 'package:flutter/material.dart';

import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import '../widgets.dart';
import 'forms.dart';

class Alert {
  final IconData icon;
  final int level; // 3 = overdue / expired, 2 = soon
  final String title, body;
  final VoidCallback? Function(BuildContext) onTap;
  Alert(this.icon, this.level, this.title, this.body, this.onTap);
}

/// Everything that needs attention, worked out from the records on this device (no push service is needed; it works offline):
/// every record type with a colour rule contributes its overdue (light red) and soon-due (orange) records.
Future<List<Alert>> loadAlerts() async {
  final out = <Alert>[];
  for (final spec in specs.values) {
    if (spec.alert == null || !Perms.canRead(spec.type)) continue;
    for (final r in await Store.list(spec.type)) {
      final l = spec.alert!(r);
      if (spec.alertRecent != null && spec.dateKey != null && daysTo(r.s(spec.dateKey!)) < -spec.alertRecent!) continue;
      if (l >= 2) out.add(Alert(spec.icon, l, spec.titleOf(r), '${spec.title} · ${spec.subtitleOf(r)}', (c) => () => openRecord(c, r)));
    }
  }
  out.sort((a, b) => b.level.compareTo(a.level));
  return out;
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return SkyScaffold(
      appBar: AppBar(title: const Text('Alerts')),
      body: Live<List<Alert>>(
        load: loadAlerts,
        builder: (c, list) => list.isEmpty
            ? const EmptyState(Icons.notifications_none_rounded, 'Nothing needs your attention right now.')
            : ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
                const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 8), child: Text('Light red = overdue or expired. Orange = due soon. Worked out on this device, so it also works offline.', style: TextStyle(fontSize: 12.5))),
                for (final a in list)
                  RowCard(
                    onTap: () => a.onTap(context)?.call(),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: alertTint(a.level), child: Icon(a.icon, color: alertColor(a.level))),
                      title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(a.body),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
              ]),
      ),
    );
  }
}
