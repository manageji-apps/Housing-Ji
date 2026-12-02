import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.badge_rounded, 'Members', const Color(0xFF2EA66B), () => Perms.canRead(tOcc), () => EntityListScreen(spec: specOcc, prefill: {'status': 'Active'})),
      Module(Icons.apartment_rounded, 'Flats and plots', const Color(0xFF2F6AE0), () => Perms.canRead(tPrem), () => EntityListScreen(spec: specPrem)),
      Module(Icons.payments_rounded, 'Dues and receipts', const Color(0xFFE5484D), () => Perms.canRead(tDue), () => EntityListScreen(spec: specDue, prefill: {'status': 'Due'})),
      Module(Icons.build_circle_rounded, 'Complaints and requests', const Color(0xFFF0668F), () => Perms.canRead(tReq), () => EntityListScreen(spec: specReq, prefill: {'raisedOn': dateStr(today()), 'status': 'Open'})),
      Module(Icons.receipt_long_rounded, 'Receipts and expenses', const Color(0xFF8B6CF0), () => Perms.canRead(tExpense), () => EntityListScreen(spec: specExpense, prefill: {'date': dateStr(today())})),
      Module(Icons.description_rounded, 'Documents', const Color(0xFF2F6AE0), () => Perms.canRead(tDoc), () => EntityListScreen(spec: specDoc)),
      Module(Icons.event_note_rounded, 'Meetings and minutes', const Color(0xFF8B6CF0), () => Perms.canRead(tMeeting), () => EntityListScreen(spec: specMeeting, prefill: {'status': 'Scheduled'})),

      Module(Icons.apartment_rounded, 'Societies', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tOcc)) (Icons.badge_rounded, 'New member', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specOcc, prefill: {'status': 'Active'})),
      if (Perms.canWrite(tDue)) (Icons.payments_rounded, 'Raise a bill', const Color(0xFFE5484D), () => EntityEditScreen(spec: specDue, prefill: {'status': 'Due'})),
      if (Perms.canWrite(tReq)) (Icons.build_circle_rounded, 'Log a request', const Color(0xFFF0668F), () => EntityEditScreen(spec: specReq, prefill: {'raisedOn': dateStr(today()), 'status': 'Open'})),
      if (Perms.canWrite(tExpense)) (Icons.receipt_long_rounded, 'Add an expense', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specExpense, prefill: {'date': dateStr(today())})),

    ];
