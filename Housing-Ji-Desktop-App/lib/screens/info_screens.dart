import 'package:flutter/material.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/db.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/sync.dart';
import '../core/util.dart';
import '../platform.dart';
import '../ui.dart';
import '../widgets.dart';
import '../support_note.dart';

// ====================================================================== profile
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    return SkyScaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: [
          Center(child: CircleAvatar(radius: 38, child: Text(app.userName.isEmpty ? '?' : app.userName[0].toUpperCase(), style: const TextStyle(fontSize: 30)))),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Name'),
            subtitle: Text(app.userName),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () async {
              final n = await askText(context, 'Your name', initial: (app.session?['name'] ?? '') as String);
              if (n != null && n.trim().isNotEmpty) await app.setName(n);
            },
          ),
          ListTile(leading: const Icon(Icons.phone_android), title: const Text('Mobile number'), subtitle: Text(app.mobile)),
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Roles'),
            subtitle: Text(app.isAdmin ? 'Super Admin (full access)' : Perms.rolesText(app.roles)),
          ),
          ListTile(leading: const Icon(Icons.business_rounded), title: const Text('Organisation'), subtitle: Text(app.orgName)),
          if (!app.isAdmin) ListTile(leading: const Icon(Icons.hub_outlined), title: const Text('Assigned societies'), subtitle: Text(app.scope.isEmpty ? 'None assigned yet' : '${app.scope.length} assigned')),
          if (app.orgCode.isNotEmpty && app.isAdmin) ListTile(leading: const Icon(Icons.vpn_key_outlined), title: const Text('Organisation code'), subtitle: Text(app.orgCode)),
          ListTile(leading: const Icon(Icons.sync), title: const Text('Last sync with the spreadsheet'), subtitle: Text(fmtDateTime(SyncEngine.instance.lastSync))),
          ListTile(leading: const Icon(Icons.smartphone), title: const Text('This device'), subtitle: Text(app.deviceId.length >= 8 ? app.deviceId.substring(0, 8) : app.deviceId)),
        ]),
      ),
    );
  }
}

// ====================================================================== audit log
class AuditScreen extends StatelessWidget {
  const AuditScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return SkyScaffold(
      appBar: AppBar(title: const Text('Audit log')),
      body: Live<List<Rec>>(
        load: Store.audits,
        builder: (c, list) => list.isEmpty
            ? const EmptyState(Icons.history, 'Nothing recorded yet.')
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (c, i) {
                  final a = list[i];
                  final action = a.s('action');
                  return ListTile(
                    dense: true,
                    leading: Icon(action == 'created' ? Icons.add_circle_outline : action == 'deleted' ? Icons.delete_outline : Icons.edit_outlined),
                    title: Text('${a.s('entity')} $action'),
                    subtitle: Text('${a.s('summary')}\nby ${a.s('by')} · ${fmtDateTime(a.s('at'))}'),
                    isThreeLine: true,
                  );
                },
              ),
      ),
    );
  }
}

// ====================================================================== privacy & security
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    const items = [
      ('Where your data is', 'Every device keeps its own copy of the records it is allowed to see. The central copy is a Google Sheet in the admin\'s Google account. Nothing is stored on any other server.'),
      ('Role-based access', 'Each person has one or more roles. The spreadsheet script, not just the app, decides what each person receives and may change.'),
      ('Readable spreadsheet', 'The sheet shows records as plain text, so anyone who can open that sheet can read everything in it. The admin should keep the sheet private and never share it.'),
      ('Organisations are isolated', 'Each organisation has its own spreadsheet and its own web app link. Nobody can reach another organisation\'s data.'),
      ('Approval and access', 'A person enters a mobile number and the invite code from the admin and is approved once. The admin can disable a person or log every device out.'),
      ('Who sees what', 'A member (who logs in with the mobile number on their record) sees only their own flat / plot, bills and requests. Staff see what their role allows. Only the manager can waive an amount.'),
      ('Audit log', 'Who created, edited or deleted a record is recorded and visible to the admin.'),
      ('Secrets', 'Each approved device holds its own secret key; the sheet stores only a hash of it. Keep the admin key safe: whoever has it can act as the admin.'),
      ('Backups', 'Backup files are encrypted with your password and contain text only. Keep the password safe - it cannot be recovered.'),
      ('Good practice', 'Use a screen lock, and log out on shared devices (logging out removes the organisation\'s records from that device).'),
    ];
    return SkyScaffold(
      appBar: AppBar(title: const Text('Privacy & Security')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final i in items) ...[
          Text(i.$1, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
          const SizedBox(height: 4),
          Text(i.$2),
          const SizedBox(height: 16),
        ],
      ]),
    );
  }
}

// ====================================================================== help & support
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) {
    const faq = [
      ('How do I log in?', 'There is no password. Enter your mobile number and name, paste the invite code from your admin, tap Request access and wait for the admin to approve. This happens only once; afterwards the app opens straight in. The admin chooses "I am the admin", follows the spreadsheet setup guide once and taps Create organization.'),
      ('How are bills raised?', 'When a member is added with a start date and rent, the bills for the term are created automatically (monthly). You can also raise a bill by hand.'),
      ('What is the late fee?', 'A late fee of 1.5% of the amount per month (or part of a month) is added when a bill is paid after its due date.'),
      ('How do I take a payment?', 'Open the bill and press Collect; a receipt number is already on the bill. It turns orange within 7 days of the due date and light red after.'),
      ('How does a member log in?', 'Put their mobile number on the member record. They install the app, choose "I am a user" and the admin approves.'),
      ('What do the colours mean?', 'Light red = overdue or expired. Orange = due soon (the admin sets the alert period). Green = fine.'),
      ('Does the app work without internet?', 'Yes. Everything is saved on the device first and copied to the spreadsheet when the internet is on.'),
      ('What is a conflict?', 'Two people changed the same record while their devices were apart. Nothing is overwritten - open Synchronization status and choose which version to keep.'),
      ('How do I download reports?', 'Reports > choose a report and a period > Excel, PDF or CSV.'),
      ('How do I back up?', 'Menu > Backup / Restore > Create backup now. Choose a password, then save or share the file somewhere safe. You are also offered a backup every time you log out.'),
      ('I lost my device (admin)', 'On the new device choose "I am the admin", enter your mobile number and name, and use "New device? Enter admin key". The admin key is in Settings on your old device and in your notes.'),
    ];
    return SkyScaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(children: [
        for (final f in faq) ExpansionTile(title: Text(f.$1), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12), expandedCrossAxisAlignment: CrossAxisAlignment.start, children: [Text(f.$2)]),
        const SectionTitle('Contact support'),
        ListTile(leading: const Icon(Icons.mail_outline), title: const Text('info@manageji.com'), onTap: () => openUrl('mailto:info@manageji.com?subject=Housing-Ji%20support')),
        ListTile(leading: const Icon(Icons.phone_outlined), title: const Text('+91 866 744 64 68'), onTap: () => openUrl('tel:+918667446468')),
        const ListTile(leading: Icon(Icons.schedule), title: Text('Monday - Friday, 9:00 AM - 5:00 PM')),
        const SupportNote(appName: 'Housing-Ji'),
        const SizedBox(height: 12),
      ]),
    );
  }
}

// ====================================================================== about
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _open(String url) => openUrl(url);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SkyScaffold(
      appBar: AppBar(title: const Text('About App')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/logo.png', width: 120, height: 120))),
        const SizedBox(height: 10),
        Center(child: Text(AppConfig.appName, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
        Center(child: Text('${AppConfig.tagline} · version ${AppConfig.version}', style: TextStyle(color: cs.outline))),
        const SizedBox(height: 12),
        const Text('Housing-Ji manages a housing society: members with flat or plot, share certificate, nominee and transfer history, monthly maintenance, water, parking and non-occupancy charges with interest on arrears, receipts and expense vouchers, general body and committee meetings with minutes, complaints and statutory records. It works offline and shares changes between your devices when the internet is on.', textAlign: TextAlign.center),
        ListTile(leading: const Icon(Icons.public), title: const Text('manageji.com'), subtitle: const Text('Visit our website'), onTap: () => _open('https://manageji.com/')),
        ListTile(leading: const Icon(Icons.mail_outline), title: const Text('info@manageji.com'), onTap: () => _open('mailto:info@manageji.com')),
        ListTile(leading: const Icon(Icons.phone_outlined), title: const Text('+91 866 744 64 68'), onTap: () => _open('tel:+918667446468')),
        const SizedBox(height: 12),
        Center(child: Image.asset('assets/manageji.png', height: 40)),
        const SizedBox(height: 6),
        Center(child: Text('© ManageJi. All rights reserved.', style: TextStyle(color: cs.outline, fontSize: 12))),
      ]),
    );
  }
}
