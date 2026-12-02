import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tPrem = 'prem';
const tOcc = 'occ';
const tDue = 'due';
const tReq = 'req';
const tExpense = 'expense';
const tDoc = 'doc';
const tMeeting = 'meeting';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tPrem, tOcc, tDue, tReq, tExpense, tDoc, tMeeting, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tPrem, tOcc};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const premTypes = ['Flat', 'Plot', 'Shop', 'Villa'];
const premStatuses = ['Vacant', 'Occupied', 'Under repair'];
const occTypes = ['Owner member', 'Associate member', 'Tenant'];
const occStatuses = ['Active', 'Notice', 'Vacated'];
const dueKinds = ['Maintenance', 'Water', 'Parking', 'Non-occupancy charge', 'Interest on arrears', 'Share fee', 'Other'];
const dueStatuses = ['Due', 'Paid', 'Waived'];
const modes = ['Cash', 'UPI', 'Cheque', 'Bank transfer', 'Card'];
const priorities = ['Low', 'Medium', 'High'];
const reqCats = ['Plumbing', 'Electrical', 'Lift', 'Cleaning', 'Security', 'Other'];
const reqStatuses = ['Open', 'Assigned', 'Resolved', 'Closed'];
const expHeads = ['Maintenance', 'Salaries', 'Electricity', 'Water', 'Repairs', 'Audit fee', 'Statutory fees', 'Other'];
const docKinds = ['Share register', 'Nomination register', 'Audit report', 'Registration', 'Insurance', 'Other'];
const meetKinds = ['General body', 'Committee', 'Special'];
const meetStatuses = ['Scheduled', 'Held', 'Cancelled'];

final specUnit = Spec(
  type: tUnit, title: 'Society', plural: 'Societies', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specPrem = Spec(
  type: tPrem, title: 'Flat / plot', plural: 'Flats and plots', icon: Icons.apartment_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('code', 'Flat / plot number', FT.text, req: true),
    Fld('place', 'Block / property / address', FT.text),
    Fld('type', 'Type', FT.choice, opts: premTypes, def: 'Flat'),
    Fld('area', 'Area (sq ft)', FT.number),
    Fld('rent', 'Monthly rent / charge', FT.money),
    Fld('deposit', 'Deposit', FT.money),
    Fld('status', 'Status', FT.choice, opts: premStatuses, def: 'Vacant'),
    Fld('unitId', 'Society', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('code'), r.s('place')], ' - '),
  subtitleOf: (r) => _joinNonEmpty([r.s('type'), money(num_(r, 'rent')), r.s('status')]),
  statusKey: 'status',
  alert: (r) => r.s('status') == 'Under repair' ? 3 : (r.s('status') == 'Vacant' ? 2 : 1),
  beforeSave: premBefore,
  actions: [
      RecAction('Under repair', Icons.build_rounded, (r) => r.s('status') == 'Vacant', (r) => {'status': 'Under repair'}, roles: {'org_admin', 'secretary'}, confirm: 'Take out of use for repair?', ),
      RecAction('Repaired', Icons.check_circle_outline, (r) => r.s('status') == 'Under repair', (r) => {'status': 'Vacant'}, roles: {'org_admin', 'secretary'}, ),
    ],
  children: [ChildDef(tOcc, 'premId', 'Members'), ChildDef(tReq, 'premId', 'Complaints and requests'), ChildDef(tDoc, 'premId', 'Documents')],
);

final specOcc = Spec(
  type: tOcc, title: 'Member', plural: 'Members', icon: Icons.badge_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('name', 'Member name', FT.text, req: true),
    Fld('mobile', 'Mobile (logs in with this)', FT.phone, req: true),
    Fld('type', 'Type', FT.choice, opts: occTypes, def: 'Owner member'),
    Fld('idProof', 'ID proof', FT.text),
    Fld('premId', 'Flat / plot', FT.ref, ref: tPrem, req: true),
    Fld('start', 'Start date', FT.date),
    Fld('end', 'End date', FT.date),
    Fld('rent', 'Monthly rent / charge', FT.money),
    Fld('noticeDays', 'Notice period (days)', FT.number),
    Fld('deposit', 'Deposit held', FT.money),
    Fld('depositAdjusted', 'Deposit adjusted', FT.money),
    Fld('depositRefunded', 'Deposit refunded', FT.money),
    Fld('shareNo', 'Share certificate number', FT.text),
    Fld('nominee', 'Nominee', FT.text),
    Fld('transfers', 'Transfer history', FT.multiline),
    Fld('status', 'Status', FT.choice, opts: occStatuses, def: 'Active'),
    Fld('vacatedOn', 'Left on', FT.date),
    Fld('unitId', 'Society', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => r.s('name'),
  subtitleOf: (r) => _joinNonEmpty([r.s('premName'), r.s('type'), r.s('end').isEmpty ? '' : 'until ' + fmtDate(r.s('end')), r.s('status')]),
  statusKey: 'status',
  dateKey: 'end',
  alert: (r) => occAlert(r),
  beforeSave: occBefore,
  afterSave: occAfter,
  actions: [
      RecAction('Give notice', Icons.notification_important_rounded, (r) => r.s('status') == 'Active', (r) => {'status': 'Notice'}, roles: {'org_admin', 'secretary'}, confirm: 'Record that notice has been given?', ),
      RecAction('Vacated', Icons.logout_rounded, (r) => r.s('status') == 'Active' || r.s('status') == 'Notice', (r) => {'status': 'Vacated', 'vacatedOn': dateStr(today())}, roles: {'org_admin', 'secretary'}, confirm: 'Mark as left today? The flat / plot becomes vacant.', ),
    ],
  children: [ChildDef(tDue, 'occId', 'Dues and receipts'), ChildDef(tReq, 'occId', 'Complaints and requests')],
);

final specDue = Spec(
  type: tDue, title: 'Bill', plural: 'Dues and receipts', icon: Icons.payments_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('occId', 'Member', FT.ref, ref: tOcc, req: true),
    Fld('kind', 'Type', FT.choice, opts: dueKinds, def: 'Maintenance'),
    Fld('month', 'For month', FT.text),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('dueDate', 'Due date', FT.date, req: true),
    Fld('paidOn', 'Paid on', FT.date),
    Fld('mode', 'Payment mode', FT.choice, opts: modes),
    Fld('lateFee', 'Late fee / interest', FT.money, hint: 'Worked out when paid late'),
    Fld('total', 'Total', FT.money, hint: 'Worked out for you'),
    Fld('status', 'Status', FT.choice, opts: dueStatuses, def: 'Due'),
    Fld('notes', 'Notes', FT.text),
    Fld('unitId', 'Society', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('occName')], ' - '),
  subtitleOf: (r) => _joinNonEmpty([r.s('kind'), r.s('month'), money(num_(r, 'total') > 0 ? num_(r, 'total') : num_(r, 'amount')), r.s('status') == 'Paid' ? 'paid ' + fmtDate(r.s('paidOn')) : 'due ' + fmtDate(r.s('dueDate'))]),
  statusKey: 'status',
  numberPrefix: 'SOC',
  dateKey: 'dueDate',
  descending: true,
  alert: (r) => dueAlert(r),
  beforeSave: dueBefore,
  actions: [
      RecAction('Collect', Icons.paid_rounded, (r) => r.s('status') == 'Due', (r) => {'status': 'Paid', 'paidOn': dateStr(today())}, roles: {'org_admin', 'secretary', 'treasurer'}, confirm: 'Record this as received today? A late fee is added if it is late.', ),
      RecAction('Waive', Icons.money_off_rounded, (r) => r.s('status') == 'Due', (r) => {'status': 'Waived'}, roles: {'org_admin', 'secretary'}, confirm: 'Waive this amount?', ),
    ],
);

final specReq = Spec(
  type: tReq, title: 'Complaint', plural: 'Complaints and requests', icon: Icons.build_circle_rounded, color: const Color(0xFFF0668F),
  fields: [
    Fld('title', 'Issue', FT.text, req: true),
    Fld('premId', 'Flat / plot', FT.ref, ref: tPrem),
    Fld('occId', 'Member', FT.ref, ref: tOcc, hint: 'Leave empty if you are the member - it is filled for you'),
    Fld('category', 'Category', FT.choice, opts: reqCats, def: 'Plumbing'),
    Fld('priority', 'Priority', FT.choice, opts: priorities, def: 'Medium'),
    Fld('details', 'Details', FT.multiline),
    Fld('raisedOn', 'Raised on', FT.date),
    Fld('assignedTo', 'Assigned to', FT.text),
    Fld('cost', 'Cost', FT.money),
    Fld('status', 'Status', FT.choice, opts: reqStatuses, def: 'Open'),
    Fld('resolvedOn', 'Resolved on', FT.date),
    Fld('unitId', 'Society', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => r.s('title'),
  subtitleOf: (r) => _joinNonEmpty([r.s('premName'), r.s('priority'), r.s('assignedTo'), r.s('status')]),
  statusKey: 'status',
  dateKey: 'raisedOn',
  descending: true,
  alert: (r) => r.s('status') == 'Resolved' || r.s('status') == 'Closed' ? 1 : (r.s('priority') == 'High' || (r.s('raisedOn').isNotEmpty && daysTo(r.s('raisedOn')) < -7) ? 3 : 2),
  beforeSave: reqBefore,
  actions: [
      RecAction('Assign', Icons.person_add_alt_1_rounded, (r) => r.s('status') == 'Open', (r) => {'status': 'Assigned'}, roles: {'org_admin', 'secretary'}, ),
      RecAction('Resolve', Icons.task_alt, (r) => r.s('status') == 'Open' || r.s('status') == 'Assigned', (r) => {'status': 'Resolved', 'resolvedOn': dateStr(today())}, roles: {'org_admin', 'secretary'}, confirm: 'Mark as resolved?', ),
    ],
);

final specExpense = Spec(
  type: tExpense, title: 'Expense voucher', plural: 'Receipts and expenses', icon: Icons.receipt_long_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('date', 'Date', FT.date, req: true),
    Fld('head', 'Expense head', FT.choice, opts: expHeads, def: 'Maintenance'),
    Fld('item', 'Details', FT.text, req: true),
    Fld('premId', 'Flat / plot (if for one)', FT.ref, ref: tPrem),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('paidTo', 'Paid to', FT.text),
    Fld('mode', 'Paid by', FT.choice, opts: modes),
    Fld('unitId', 'Society', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('item')], ' - '),
  subtitleOf: (r) => _joinNonEmpty([r.s('head'), money(num_(r, 'amount')), fmtDate(r.s('date'))]),
  numberPrefix: 'VCH',
  dateKey: 'date',
  descending: true,
  alert: (r) => 1,
  beforeSave: expenseBefore,
);

final specDoc = Spec(
  type: tDoc, title: 'Document', plural: 'Documents and expiry', icon: Icons.description_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('title', 'Document', FT.text, req: true),
    Fld('kind', 'Type', FT.choice, opts: docKinds, def: 'Share register'),
    Fld('premId', 'Flat / plot', FT.ref, ref: tPrem),
    Fld('expiry', 'Expiry / renewal date', FT.date),
    Fld('link', 'Link to the file', FT.text),
    Fld('notes', 'Notes', FT.text),
    Fld('unitId', 'Society', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => r.s('title'),
  subtitleOf: (r) => _joinNonEmpty([r.s('kind'), r.s('premName'), r.s('expiry').isEmpty ? '' : 'expires ' + fmtDate(r.s('expiry'))]),
  dateKey: 'expiry',
  alert: (r) => docAlert(r),
  beforeSave: docBefore,
);

final specMeeting = Spec(
  type: tMeeting, title: 'Meeting', plural: 'Meetings and minutes', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('title', 'Title', FT.text, req: true),
    Fld('kind', 'Type', FT.choice, opts: meetKinds, def: 'Committee'),
    Fld('date', 'Date', FT.date, req: true),
    Fld('venue', 'Venue', FT.text),
    Fld('agenda', 'Agenda', FT.multiline),
    Fld('minutes', 'Minutes', FT.multiline),
    Fld('resolutions', 'Resolutions / decisions', FT.multiline),
    Fld('attendance', 'Attendance (count)', FT.number),
    Fld('status', 'Status', FT.choice, opts: meetStatuses, def: 'Scheduled'),
    Fld('unitId', 'Society', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => r.s('title'),
  subtitleOf: (r) => _joinNonEmpty([r.s('kind'), fmtDate(r.s('date')), r.s('status')]),
  statusKey: 'status',
  dateKey: 'date',
  descending: true,
  alert: (r) => r.s('status') == 'Held' || r.s('status') == 'Cancelled' ? 0 : dateAlert(r.s('date'), 7),
  beforeSave: meetingBefore,
  actions: [
      RecAction('Held', Icons.task_alt, (r) => r.s('status') == 'Scheduled', (r) => {'status': 'Held'}, roles: {'org_admin', 'secretary'}, confirm: 'Mark as held? Minutes must be written.', ),
    ],
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tPrem: specPrem,
  tOcc: specOcc,
  tDue: specDue,
  tReq: specReq,
  tExpense: specExpense,
  tDoc: specDoc,
  tMeeting: specMeeting,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tDue && f.key == 'status' && !Perms.hasAny({'org_admin', 'secretary'})) return [for (final o in f.opts) if (o != 'Waived') o];
  if (spec.type == tDue && f.key == 'status' && !Perms.hasAny({'org_admin', 'secretary', 'treasurer'})) return [for (final o in f.opts) if (o != 'Paid') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}


// ====================================================================== premises rules
void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _n(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;
const _latePct = 1.5;
const _genMonths = 12;
const _singleOccupant = false;
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

bool _live(String s) => s == 'Active' || s == 'Notice';

Future<Rec?> _me() async {
  final me = normMobile(AppState.instance.mobile);
  for (final x in await Store.list(tOcc)) {
    if (normMobile(x.s('mobile')) == me && _live(x.s('status'))) return x;
  }
  return null;
}

/// Light red = agreement ended but still in occupation, orange = ends within 30 days or notice given.
int occAlert(Rec r) {
  final s = r.s('status');
  if (s == 'Vacated') return 0;
  if (s == 'Notice') return 2;
  if (r.s('end').isEmpty) return 1;
  return daysTo(r.s('end')) < 0 ? 3 : (daysTo(r.s('end')) <= 30 ? 2 : 1);
}

int dueAlert(Rec r) {
  final s = r.s('status');
  if (s == 'Paid') return 1;
  if (s == 'Waived') return 0;
  return dateAlert(r.s('dueDate'), 7);
}

int docAlert(Rec r) => r.s('expiry').isEmpty ? 1 : dateAlert(r.s('expiry'), 30);

Future<Map<String, dynamic>?> premBefore(Map<String, dynamic> data, Rec? existing) async {
  data['ownerMobile'] = normMobile('${data['ownerMobile'] ?? ''}');
  data['mobile'] = data['ownerMobile'];
  if (_n(data['rent']) < 0 || _n(data['deposit']) < 0) {
    _say('Amounts cannot be negative.');
    return null;
  }
  if (existing == null) {
    final dup = (await Store.list(tPrem)).where((x) => x.s('code').toLowerCase() == '${data['code']}'.toLowerCase() && x.s('place').toLowerCase() == '${data['place'] ?? ''}'.toLowerCase() && x.s('unitId') == '${data['unitId'] ?? ''}');
    if (dup.isNotEmpty) {
      _say('${data['code']} already exists.');
      return null;
    }
  }
  return data;
}

Future<Map<String, dynamic>?> occBefore(Map<String, dynamic> data, Rec? existing) async {
  data['mobile'] = normMobile('${data['mobile'] ?? ''}');
  final p = await Store.get('${data['premId'] ?? ''}');
  if (p == null) {
    _say('Choose the flat / plot.');
    return null;
  }
  if ('${data['unitId'] ?? ''}'.isEmpty) data['unitId'] = p.s('unitId');
  final st = '${data['status']}';
  final s0 = '${data['start'] ?? ''}', e0 = '${data['end'] ?? ''}';
  if (s0.isNotEmpty && e0.isNotEmpty && e0.compareTo(s0) < 0) {
    _say('End date is before the start date.');
    return null;
  }
  if (_live(st)) {
    if (p.s('status') == 'Under repair') {
      _say('${p.s('code')} is under repair.');
      return null;
    }
    if (_singleOccupant) {
      for (final o in await Store.list(tOcc)) {
        if (o.id != existing?.id && o.s('premId') == p.id && _live(o.s('status'))) {
          _say('${p.s('code')} is already with ${o.s('name')}.');
          return null;
        }
      }
    }
  }
  if (_n(data['rent']) <= 0) data['rent'] = _n(p.s('rent'));
  if (_n(data['deposit']) <= 0 && existing == null) data['deposit'] = _n(p.s('deposit'));
  if (_n(data['depositAdjusted']) + _n(data['depositRefunded']) > _n(data['deposit']) + 0.5) {
    _say('Deposit adjusted + refunded is more than the deposit held.');
    return null;
  }
  if (st == 'Vacated' && '${data['vacatedOn'] ?? ''}'.isEmpty) data['vacatedOn'] = dateStr(today());
  if (st == 'Active' && s0.isEmpty) data['start'] = dateStr(today());
  return data;
}

/// Keeps the status of the flat / plot in step and builds the dues schedule for a new occupant.
Future<void> occAfter(Rec r) async {
  final p = await Store.get(r.s('premId'));
  if (p == null) return;
  final others = (await Store.list(tOcc)).any((o) => o.id != r.id && o.s('premId') == p.id && _live(o.s('status')));
  final want = _live(r.s('status')) || others ? 'Occupied' : (p.s('status') == 'Under repair' ? 'Under repair' : 'Vacant');
  if (p.s('status') != want && p.s('status') != 'Under repair') await Store.save(tPrem, id: p.id, data: {...p.data, 'status': want}, audit: false);
  if (r.s('status') != 'Active' || _n(r.s('rent')) <= 0 || false) return;
  final has = (await Store.list(tDue)).any((d) => d.s('occId') == r.id);
  if (has) return;
  final start = DateTime.tryParse(r.s('start')) ?? today();
  var months = _genMonths;
  final end = DateTime.tryParse(r.s('end'));
  if (end != null) {
    months = (end.year - start.year) * 12 + end.month - start.month + (end.day >= start.day ? 1 : 0);
    if (months > 36) months = 36;
    if (months < 1) months = 1;
  }
  final esc = _n(r.s('escalation'));
  for (var i = 0; i < months; i++) {
    final m = DateTime(start.year, start.month + i, 1);
    final day = start.day > 28 ? 28 : start.day;
    final due = DateTime(m.year, m.month, day);
    var amt = _n(r.s('rent'));
    for (var k = 0; k < i ~/ 12; k++) {
      amt = amt * (1 + esc / 100);
    }
    await Store.save(tDue, data: {
      'occId': r.id, 'occName': r.s('name'), 'premName': r.s('premName').isEmpty ? p.s('code') : r.s('premName'), 'kind': 'Maintenance', 'month': '${_months[m.month - 1]} ${m.year}', 'amount': double.parse(amt.toStringAsFixed(2)),
      'dueDate': dateStr(due), 'status': 'Due', 'mobile': r.s('mobile'), 'unitId': r.s('unitId'),
    }, audit: false);
  }
}

Future<Map<String, dynamic>?> dueBefore(Map<String, dynamic> data, Rec? existing) async {
  final o = await Store.get('${data['occId'] ?? ''}');
  if (o == null) {
    _say('Choose the member.');
    return null;
  }
  data['mobile'] = o.s('mobile');
  if ('${data['unitId'] ?? ''}'.isEmpty) data['unitId'] = o.s('unitId');
  data['premName'] = o.s('premName');
  final amt = _n(data['amount']);
  if (amt <= 0) {
    _say('Enter the amount.');
    return null;
  }
  if ('${data['dueDate'] ?? ''}'.isEmpty) {
    _say('Enter the due date.');
    return null;
  }
  final st = '${data['status']}';
  if (existing == null) {
    final dup = (await Store.list(tDue)).any((d) => d.s('occId') == o.id && d.s('kind') == '${data['kind']}' && d.s('month') == '${data['month'] ?? ''}' && '${data['month'] ?? ''}'.isNotEmpty);
    if (dup) {
      _say('This ${data['kind']} for ${data['month']} is already raised for ${o.s('name')}.');
      return null;
    }
  }
  if (st == 'Paid') {
    if ('${data['paidOn'] ?? ''}'.isEmpty) data['paidOn'] = dateStr(today());
    final late = (DateTime.tryParse('${data['paidOn']}') ?? today()).difference(DateTime.tryParse('${data['dueDate']}') ?? today()).inDays;
    final months = late <= 0 ? 0 : ((late + 29) ~/ 30);
    data['lateFee'] = double.parse((amt * _latePct / 100 * months).toStringAsFixed(2));
  } else if (st == 'Waived') {
    data['lateFee'] = 0;
  }
  data['total'] = double.parse((amt + _n(data['lateFee'])).toStringAsFixed(2));
  return data;
}

Future<Map<String, dynamic>?> reqBefore(Map<String, dynamic> data, Rec? existing) async {
  Rec? o = await Store.get('${data['occId'] ?? ''}');
  o ??= await _me();
  final p = await Store.get('${data['premId'] ?? ''}');
  data['occId'] = o?.id ?? '';
  data['mobile'] = existing?.s('mobile').isNotEmpty == true ? existing!.s('mobile') : (o?.s('mobile') ?? normMobile(AppState.instance.mobile));
  if ('${data['premId'] ?? ''}'.isEmpty && o != null) data['premId'] = o.s('premId');
  if ('${data['unitId'] ?? ''}'.isEmpty) data['unitId'] = p?.s('unitId') ?? o?.s('unitId') ?? '';
  if ('${data['raisedOn'] ?? ''}'.isEmpty) data['raisedOn'] = dateStr(today());
  if (_n(data['cost']) < 0) {
    _say('Cost cannot be negative.');
    return null;
  }
  if ('${data['status']}' == 'Resolved' && '${data['resolvedOn'] ?? ''}'.isEmpty) data['resolvedOn'] = dateStr(today());
  return data;
}

Future<Map<String, dynamic>?> expenseBefore(Map<String, dynamic> data, Rec? existing) async {
  final p = await Store.get('${data['premId'] ?? ''}');
  if ('${data['unitId'] ?? ''}'.isEmpty) data['unitId'] = p?.s('unitId') ?? '';
  if (_n(data['amount']) <= 0) {
    _say('Enter the amount.');
    return null;
  }
  if ('${data['date'] ?? ''}'.isEmpty) data['date'] = dateStr(today());
  return data;
}

Future<Map<String, dynamic>?> docBefore(Map<String, dynamic> data, Rec? existing) async {
  final p = await Store.get('${data['premId'] ?? ''}');
  if ('${data['unitId'] ?? ''}'.isEmpty) data['unitId'] = p?.s('unitId') ?? '';
  return data;
}

Future<Map<String, dynamic>?> meetingBefore(Map<String, dynamic> data, Rec? existing) async {
  if ('${data['status']}' == 'Held' && '${data['minutes'] ?? ''}'.trim().isEmpty) {
    _say('Write the minutes before marking the meeting held.');
    return null;
  }
  return data;
}
