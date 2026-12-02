import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/users.dart';
import '../ui.dart';
import '../widgets.dart';
import 'auth_screens.dart';
import 'backup_screen.dart';
import 'dashboard.dart';
import 'forms.dart';
import 'info_screens.dart';
import 'modules.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'sync_screen.dart';

/// Windows layout.
///   < 760 px   phone layout (bottom bar, round + button, slide-out menu)
///   760-1060   slim icon sidebar + content
///   > 1060     full sidebar (organisation, user, Quick add, all modules, sync status, logout) + content
/// Screens open inside the content area, so the sidebar stays.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();
  String _current = 'Home';

  void _open(Widget w, {String? label}) {
    final n = _nav.currentState;
    if (n == null) return;
    n.popUntil((r) => r.isFirst);
    if (label == 'Home') {
      setState(() => _current = 'Home');
      return;
    }
    n.push(MaterialPageRoute(builder: (_) => w));
    setState(() => _current = label ?? '');
  }

  void _push(Widget w) => _nav.currentState?.push(MaterialPageRoute(builder: (_) => w));

  void _quickAdd() {
    final items = quickAddItems();
    if (items.isEmpty) {
      final c = navKey.currentContext;
      if (c != null) toast(c, 'Nothing to add with your role. Ask the admin if you need more access.');
      return;
    }
    showDialog(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('Quick add', style: serif(22)),
        children: [
          for (final i in items)
            ListTile(
              leading: CircleAvatar(backgroundColor: i.$3.withValues(alpha: 0.15), child: Icon(i.$1, color: i.$3)),
              title: Text(i.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: () { Navigator.pop(c); _push(i.$4()); },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      if (w < 760) return const _PhoneHome();
      final full = w > 1060;
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Row(children: [
        _Sidebar(full: full, current: _current, onOpen: _open, onQuickAdd: _quickAdd, onMore: _push),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12, right: 12),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              child: Navigator(
                key: _nav,
                onGenerateRoute: (_) => MaterialPageRoute(
                  builder: (_) => SkyScaffold(
                    header: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                      child: Row(children: [const Spacer(), const BrandTitle(), const Spacer()]),
                    ),
                    body: DashboardBody(open: _push, showTools: false),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
      );
    });
  }
}

/// The phone layout is the same screen as in the Android app, kept here for narrow windows.
class _PhoneHome extends StatelessWidget {
  const _PhoneHome();
  @override
  Widget build(BuildContext context) {
    void open(Widget w) => go(context, w);
    return SkyScaffold(
      header: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Row(children: [
            PopupMenuButton<int>(
              tooltip: 'Menu',
              icon: const Icon(Icons.menu_rounded, color: Colors.white),
              onSelected: (i) {
                final m = visibleModules();
                if (i < m.length) open(m[i].build());
              },
              itemBuilder: (_) => [for (var i = 0; i < visibleModules().length; i++) PopupMenuItem(value: i, child: Text(visibleModules()[i].label))],
            ),
            const Spacer(),
            const BrandTitle(),
            const Spacer(),
            IconButton(tooltip: 'Alerts', onPressed: () => open(const NotificationsScreen()), icon: const Icon(Icons.notifications_none_rounded, color: Colors.white)),
          ]),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: BrandFab(
        icon: Icons.add, tooltip: 'Quick add',
        onPressed: () {
          final items = quickAddItems();
          if (items.isEmpty) return toast(context, 'Nothing to add with your role.');
          showModalBottomSheet(
            context: context,
            builder: (c) => SafeArea(child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
              Text('Quick add', style: serif(24)),
              for (final i in items) ListTile(leading: CircleAvatar(backgroundColor: i.$3.withValues(alpha: 0.15), child: Icon(i.$1, color: i.$3)), title: Text(i.$2), onTap: () { Navigator.pop(c); go(context, i.$4()); }),
            ])),
          );
        },
      ),
      body: DashboardBody(open: open),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final bool full;
  final String current;
  final void Function(Widget, {String? label}) onOpen;
  final VoidCallback onQuickAdd;
  final void Function(Widget) onMore;
  const _Sidebar({required this.full, required this.current, required this.onOpen, required this.onQuickAdd, required this.onMore});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final mods = visibleModules();
    final width = full ? 264.0 : 76.0;

    Widget entry(IconData icon, String label, bool selected, VoidCallback tap, {Widget? badge}) {
      final ic = badge ?? Icon(icon, color: selected ? Colors.white : Colors.white.withValues(alpha: 0.85));
      return Tooltip(
        message: full ? '' : label,
        child: Material(
          color: selected ? Colors.white.withValues(alpha: 0.22) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: tap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: full ? 14 : 0, vertical: 11),
              child: full
                  ? Row(children: [ic, const SizedBox(width: 12), Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)))])
                  : Center(child: ic),
            ),
          ),
        ),
      );
    }

    Widget moreMenu = PopupMenuButton<int>(
      tooltip: 'More',
      offset: const Offset(60, -240),
      onSelected: (i) {
        final items = <Widget>[const ProfileScreen(), const SettingsScreen(), const SyncScreen(), const BackupScreen(), const AuditScreen(), const PrivacyScreen(), const HelpScreen(), const AboutScreen()];
        onMore(items[i]);
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 0, child: Text('Profile')),
        const PopupMenuItem(value: 1, child: Text('Settings')),
        const PopupMenuItem(value: 2, child: Text('Synchronization status')),
        const PopupMenuItem(value: 3, child: Text('Backup / Restore')),
        if (app.isAdmin) const PopupMenuItem(value: 4, child: Text('Audit log')),
        const PopupMenuItem(value: 5, child: Text('Privacy & Security')),
        const PopupMenuItem(value: 6, child: Text('Help & Support')),
        const PopupMenuItem(value: 7, child: Text('About')),
      ],
      child: IgnorePointer(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: full ? 14 : 0, vertical: 11),
          child: full ? const Row(children: [Icon(Icons.more_horiz, color: Colors.white), SizedBox(width: 12), Text('More', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500))]) : const Center(child: Icon(Icons.more_horiz, color: Colors.white)),
        ),
      ),
    );

    return SizedBox(
      width: width,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (full)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
                child: Row(children: [
                  Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)), child: const ClipOval(child: OrgAvatar(size: 44))),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(app.orgName, maxLines: 1, overflow: TextOverflow.ellipsis, style: serif(18, color: Colors.white)),
                    Text(app.userName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    Text(app.isAdmin ? 'Super Admin' : Perms.rolesText(app.roles), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                  ])),
                ]),
              )
            else
              Padding(padding: const EdgeInsets.only(bottom: 10), child: Center(child: Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)), child: const ClipOval(child: OrgAvatar(size: 44))))),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: brandNavy, minimumSize: Size(0, full ? 46 : 46), padding: EdgeInsets.zero),
              onPressed: onQuickAdd,
              icon: const Icon(Icons.add),
              label: full ? const Text('Quick add') : const SizedBox.shrink(),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(children: [
                entry(Icons.home_rounded, 'Dashboard', current == 'Home', () => onOpen(const SizedBox(), label: 'Home')),
                for (final m in mods)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: entry(
                      m.icon, m.label, current == m.label, () => onOpen(m.build(), label: m.label),
                      badge: m.badge
                          ? ValueListenableBuilder<int>(valueListenable: Users.pending, builder: (_, n, child) => Badge(isLabelVisible: n > 0, label: Text('$n'), child: child), child: Icon(m.icon, color: Colors.white.withValues(alpha: 0.85)))
                          : null,
                    ),
                  ),
              ]),
            ),
            if (full) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Center(child: SyncChipForSidebar())),
            moreMenu,
            entry(Icons.logout, 'Logout', false, () => logoutFlow(context)),
          ]),
        ),
      ),
    );
  }
}

class SyncChipForSidebar extends StatelessWidget {
  const SyncChipForSidebar({super.key});
  @override
  Widget build(BuildContext context) => SyncChip(onTap: () => navKey.currentState?.push(MaterialPageRoute(builder: (_) => const SyncScreen())));
}
