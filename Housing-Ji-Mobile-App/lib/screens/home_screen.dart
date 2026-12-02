import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../ui.dart';
import '../widgets.dart';
import 'forms.dart';
import '../core/specs.dart';
import 'auth_screens.dart';
import 'backup_screen.dart';
import 'dashboard.dart';
import 'forms.dart';
import 'info_screens.dart';
import 'modules.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'sync_screen.dart';

/// Phone layout: gradient header, dashboard on a white sheet, bottom bar with a floating + button, slide-out menu.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _quickAdd(BuildContext context) {
    final items = quickAddItems();
    if (items.isEmpty) {
      toast(context, 'Nothing to add with your role. Ask the admin if you need more access.');
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Quick add', style: serif(24)),
            const SizedBox(height: 8),
            for (final i in items)
              ListTile(
                leading: CircleAvatar(backgroundColor: i.$3.withValues(alpha: 0.15), child: Icon(i.$1, color: i.$3)),
                title: Text(i.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () { Navigator.pop(c); go(context, i.$4()); },
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    void open(Widget w) => go(context, w);
    return SkyScaffold(
      drawer: const _AppDrawer(),
      floatingActionButtonLocation: brandFabLocation,
      floatingActionButton: BrandFab(icon: Icons.add, tooltip: 'Quick add', onPressed: () => _quickAdd(context)),
      bottomNavigationBar: BrandBottomBar(items: [
        NavItem(Icons.home_rounded, 'Home', () {}, selected: true),
        NavItem(Icons.apartment_rounded, 'Members', () => open(EntityListScreen(spec: specOcc))),
        NavItem(Icons.notifications_none_rounded, 'Alerts', () => open(const NotificationsScreen())),
        NavItem(Icons.person_outline_rounded, 'Profile', () => open(const ProfileScreen())),
      ]),
      header: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Builder(
            builder: (c) => Row(children: [
              RoundIconButton(icon: Icons.menu_rounded, tooltip: 'Menu', onTap: () => Scaffold.of(c).openDrawer()),
              const Spacer(),
              const BrandTitle(),
              const Spacer(),
              Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5)), child: const ClipOval(child: OrgAvatar(size: 40))),
            ]),
          ),
        ),
      ),
      body: DashboardBody(open: open),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer();

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    void open(Widget w) {
      Navigator.pop(context);
      go(context, w);
    }

    Widget item(IconData i, String t, VoidCallback f) => ListTile(leading: Icon(i), title: Text(t, style: const TextStyle(fontWeight: FontWeight.w500)), onTap: f);

    return Drawer(
      backgroundColor: panelColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(32))),
      child: ListView(padding: EdgeInsets.zero, children: [
        Container(
          padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 22, 20, 22),
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [skyTop, brandBlue]),
            borderRadius: BorderRadius.only(bottomRight: Radius.circular(32)),
          ),
          child: Row(children: [
            Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5)), child: const ClipOval(child: OrgAvatar(size: 54))),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(app.orgName, style: serif(21, color: Colors.white)),
                Text(app.userName, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
                Text(app.isAdmin ? 'Super Admin' : Perms.rolesText(app.roles), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white70)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        for (final m in visibleModules()) item(m.icon, m.label, () => open(m.build())),
        const Divider(),
        item(Icons.person_outline, 'Profile', () => open(const ProfileScreen())),
        item(Icons.settings_outlined, 'Settings', () => open(const SettingsScreen())),
        item(Icons.sync, 'Synchronization status', () => open(const SyncScreen())),
        item(Icons.backup_outlined, 'Backup / Restore', () => open(const BackupScreen())),
        if (app.isAdmin) item(Icons.history, 'Audit log', () => open(const AuditScreen())),
        item(Icons.privacy_tip_outlined, 'Privacy & Security', () => open(const PrivacyScreen())),
        item(Icons.help_outline, 'Help & Support', () => open(const HelpScreen())),
        item(Icons.info_outline, 'About App', () => open(const AboutScreen())),
        const Divider(),
        item(Icons.logout, 'Logout', () {
          Navigator.pop(context);
          logoutFlow(context);
        }),
      ]),
    );
  }
}
