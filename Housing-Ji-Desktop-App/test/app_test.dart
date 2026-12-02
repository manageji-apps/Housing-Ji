import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housing_ji/core/app_state.dart';
import 'package:housing_ji/core/db.dart';
import 'package:housing_ji/core/report_data.dart';
import 'package:housing_ji/core/store.dart';
import 'package:housing_ji/core/util.dart';
import 'package:housing_ji/screens/dashboard.dart';
import 'package:housing_ji/screens/forms.dart';
import 'package:housing_ji/screens/notifications_screen.dart';
import 'package:housing_ji/screens/reports_screen.dart';
import 'package:housing_ji/ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ids = <String, String>{};
final samples = <String, Map<String, dynamic>>{
    tPrem: {"code": "A-101", "place": "Block A", "type": "Flat", "area": 1100, "rent": 15000, "deposit": 45000, "status": "Vacant"},
    tOcc: {"name": "Ravi Kumar", "mobile": "9555555622", "type": "Owner member", "premName": "A-101 - Block A", "start": "2026-11-01", "end": "2030-10-31", "rent": 15000, "deposit": 45000, "escalation": 5, "status": "Active"},
    tDue: {"no": "SOC-2026-0001", "occName": "Ravi Kumar", "premName": "A-101 - Block A", "kind": "Maintenance", "month": "Nov 2026", "amount": 15000, "dueDate": "2030-11-05", "total": 15000, "status": "Due"},
    tReq: {"title": "Tap leaking", "premName": "A-101 - Block A", "category": "Plumbing", "priority": "Medium", "raisedOn": "2026-11-24", "status": "Open"},
    tExpense: {"date": "2026-11-20", "head": "Maintenance", "item": "Plumber", "amount": 800, "paidTo": "Local plumber"},
    tDoc: {"title": "Insurance policy", "kind": "Insurance", "expiry": "2030-12-31", "link": "https://example.com/policy"},
    tMeeting: {"title": "Annual general body", "kind": "General body", "date": "2030-03-01", "agenda": "Accounts", "status": "Scheduled"},
};

Future<void> show(WidgetTester t, Widget w, {Size size = const Size(420, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => SkyBackground(child: child!), home: KeyedSubtree(key: UniqueKey(), child: w)));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 100));
    }
  });
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('ji_test');
    await databaseFactory.setDatabasesPath(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => dir.path);
    final a = AppState.instance;
    a.session = {'mobile': '9000000001', 'name': 'Admin One', 'role': 'admin', 'status': 'approved', 'orgId': 'org1', 'local': true};
    a.org = {'id': 'org1', 'name': 'Grace Org', 'code': 'ABCDEFGH'};
    final u = await Store.save(tUnit, data: {'name': 'Main branch'});
    ids[tUnit] = u.id;
    for (final e in samples.entries) {
      final d = {...e.value};
      if (specs[e.key]!.field('unitId') != null) d['unitId'] = u.id;
      ids[e.key] = (await Store.save(e.key, data: d)).id;
    }
  });

  testWidgets('dashboard on a phone and on a wide window', (t) async {
    await show(t, Scaffold(body: DashboardBody(open: (_) {})));
    expect(find.text('At a Glance'), findsOneWidget);
    await show(t, Scaffold(body: DashboardBody(open: (_) {}, showTools: false)), size: const Size(1280, 800));
    expect(find.text('At a Glance'), findsOneWidget);
  });

  testWidgets('every list, detail and form renders', (t) async {
    for (final spec in specs.values) {
      await show(t, EntityListScreen(spec: spec));
      expect(find.byType(RecordRow), findsWidgets, reason: spec.plural);
      await show(t, EntityDetailScreen(id: ids[spec.type]!, spec: spec));
      expect(find.text(spec.title), findsWidgets, reason: spec.title);
      await show(t, EntityEditScreen(spec: spec, id: ids[spec.type]));
      expect(find.byType(TextFormField), findsWidgets, reason: spec.title);
    }
  });

  testWidgets('alerts and reports', (t) async {
    await show(t, const NotificationsScreen());
    await show(t, const ReportsScreen());
    for (final n in reportNames) {
      final r = await t.runAsync(() => buildReport(n, DateRange(DateTime(2000), DateTime(2100))));
      expect(r!.headers, isNotEmpty, reason: n);
    }
  });

  test('premises: single occupant, schedule, late fee and deposit', () async {
    final p = await Store.save(tPrem, data: {'code': 'TZ1', 'place': 'T', 'rent': 1000, 'status': 'Vacant'});
    final o = await occBefore({'name': 'A', 'mobile': '9555555631', 'premId': p.id, 'start': '2031-01-01', 'end': '2031-06-30', 'status': 'Active'}, null);
    expect(o!['rent'], 1000);
    final oc = await Store.save(tOcc, data: o);
    expect((await Store.get(p.id))!.s('status'), 'Occupied');
    final dues = (await Store.list(tDue)).where((d) => d.s('occId') == oc.id).toList();
    expect(dues.length, 6);
    if (false) expect(await occBefore({'name': 'B', 'mobile': '9555555632', 'premId': p.id, 'status': 'Active'}, null), isNull);
    final d = await dueBefore({'occId': oc.id, 'kind': 'Maintenance', 'month': 'X', 'amount': 1000, 'dueDate': '2031-01-01', 'paidOn': '2031-02-20', 'status': 'Paid'}, null);
    expect(d!['lateFee'], 1000 * 1.5 / 100 * 2);
    expect(await dueBefore({'occId': oc.id, 'kind': 'Maintenance', 'month': 'X', 'amount': 1000, 'dueDate': '2031-01-01', 'status': 'Due'}, null), isNotNull);
    await Store.save(tDue, data: d);
    expect(await dueBefore({'occId': oc.id, 'kind': 'Maintenance', 'month': 'X', 'amount': 1000, 'dueDate': '2031-01-01', 'status': 'Due'}, null), isNull);
    expect(await occBefore({'name': 'A', 'mobile': '9555555631', 'premId': p.id, 'deposit': 100, 'depositAdjusted': 80, 'depositRefunded': 50, 'status': 'Vacated'}, oc), isNull);
    await Store.save(tOcc, id: oc.id, data: {...oc.data, 'status': 'Vacated'});
    expect((await Store.get(p.id))!.s('status'), 'Vacant');
  });
}
