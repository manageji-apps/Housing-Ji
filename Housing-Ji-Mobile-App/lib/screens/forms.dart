import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/db.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import '../widgets.dart';

void go(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));

List<String> optionsFor(Spec spec, Fld f, Map<String, dynamic> v, Map<String, Rec> units) => domainOptions(spec, f, v);

String refName(Map<String, Map<String, String>> refs, String type, dynamic id) => refs[type]?['$id'] ?? (('$id').isEmpty ? '' : '(not available)');

/// Loads the names of every record type a spec refers to.
Future<Map<String, Map<String, String>>> loadRefs(Spec spec, {bool forEdit = false}) async {
  final out = <String, Map<String, String>>{};
  for (final f in [...spec.fields, ...spec.privFields]) {
    if (f.ref != null && !out.containsKey(f.ref)) {
      final all = await Store.names(f.ref!);
      // people can only put records into the units they are assigned to
      if (forEdit && f.ref == tUnit && !Perms.seesAllUnits && !AppState.instance.isAdmin && spec.type != tUnit) {
        all.removeWhere((id, _) => !AppState.instance.scope.contains(id));
      }
      out[f.ref!] = all;
    }
  }
  return out;
}

// ====================================================================== pickers
Future<String?> pickOne(BuildContext context, String title, Map<String, String> items, {String? current}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (c) => _PickSheet(title: title, items: items, multi: false, selected: {if (current != null && current.isNotEmpty) current}),
  ).then((v) => v);
}

Future<Set<String>?> pickMany(BuildContext context, String title, Map<String, String> items, Set<String> current) async {
  final r = await showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    builder: (c) => _PickSheet(title: title, items: items, multi: true, selected: current),
  );
  return r;
}

class _PickSheet extends StatefulWidget {
  final String title;
  final Map<String, String> items;
  final bool multi;
  final Set<String> selected;
  const _PickSheet({required this.title, required this.items, required this.multi, required this.selected});
  @override
  State<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends State<_PickSheet> {
  late final Set<String> _sel = {...widget.selected};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final entries = widget.items.entries.where((e) => e.value.toLowerCase().contains(_q)).toList()..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 6), child: Row(children: [
              Expanded(child: Text(widget.title, style: serif(22))),
              if (widget.multi) FilledButton(onPressed: () => Navigator.pop(context, _sel), child: const Text('Done')),
            ])),
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: TextField(decoration: searchDecoration('Search'), onChanged: (v) => setState(() => _q = v.trim().toLowerCase()))),
            Expanded(
              child: entries.isEmpty
                  ? const EmptyState(Icons.search_off, 'Nothing to choose from yet.')
                  : ListView(children: [
                      for (final e in entries)
                        widget.multi
                            ? CheckboxListTile(value: _sel.contains(e.key), title: Text(e.value), onChanged: (v) => setState(() => v == true ? _sel.add(e.key) : _sel.remove(e.key)))
                            : ListTile(title: Text(e.value), trailing: _sel.contains(e.key) ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(context, e.key)),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class TimeField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  const TimeField({super.key, required this.label, required this.controller});
  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        readOnly: true,
        decoration: InputDecoration(labelText: label, suffixIcon: controller.text.isEmpty ? const Icon(Icons.schedule, size: 20) : IconButton(icon: const Icon(Icons.clear), onPressed: () => controller.clear())),
        onTap: () async {
          final parts = controller.text.split(':');
          final init = parts.length == 2 ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 9, minute: int.tryParse(parts[1]) ?? 0) : const TimeOfDay(hour: 9, minute: 0);
          final t = await showTimePicker(context: context, initialTime: init);
          if (t != null) controller.text = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
        },
      );
}

// ====================================================================== status chip
class StatusChip extends StatelessWidget {
  final String text;
  const StatusChip(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    final c = statusColor(text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 11.5)),
    );
  }
}

// ====================================================================== edit form
typedef BeforeSave = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);

class EntityEditScreen extends StatefulWidget {
  final Spec spec;
  final String? id;
  final Map<String, dynamic> prefill;
  final Set<String> locked; // fields that cannot be changed (e.g. the activity of a report)
  final BeforeSave? beforeSave;
  final void Function(Rec)? afterSave;
  final String? titleOverride;
  final List<String> questions; // extra free-text questions (a ministry's own report questions); answers go to data['answers']
  const EntityEditScreen({super.key, required this.spec, this.id, this.prefill = const {}, this.locked = const {}, this.beforeSave, this.afterSave, this.titleOverride, this.questions = const []});
  @override
  State<EntityEditScreen> createState() => _EntityEditScreenState();
}

class _EntityEditScreenState extends State<EntityEditScreen> {
  final _form = GlobalKey<FormState>();
  final Map<String, TextEditingController> _c = {};
  final Map<String, dynamic> _v = {};
  final Map<String, TextEditingController> _q = {};
  Map<String, Map<String, String>> _refs = {};
  Map<String, Rec> _ministries = {};
  Rec? _existing;
  bool _loading = true, _busy = false;

  Spec get spec => widget.spec;
  List<Fld> get _all => [...spec.fields, ...spec.privFields];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _refs = await loadRefs(spec, forEdit: true);
    _ministries = {for (final m in await Store.list(tUnit)) m.id: m};
    if (widget.id != null) {
      _existing = await Store.get(widget.id!);
      if (_existing != null) _v.addAll(_existing!.data);
      if (spec.privType != null) {
        final p = await Store.priv(widget.id!);
        if (p != null) _v.addAll(p.data);
      }
    }
    if (_existing == null) {
      for (final f in _all) {
        if (f.def != null) _v[f.key] = f.def;
      }
      if (spec.field('unitId') != null) {
        final mine = AppState.instance.scope;
        if (mine.length == 1) _v['unitId'] = mine.first;
      }
      _v.addAll(widget.prefill);
    }
    final answers = Map<String, dynamic>.from((_v['answers'] as Map?) ?? const {});
    for (final q in widget.questions) {
      _q[q] = TextEditingController(text: '${answers[q] ?? ''}');
    }
    for (final f in _all) {
      if (const {FT.text, FT.multiline, FT.number, FT.money, FT.date, FT.time, FT.phone, FT.email}.contains(f.t)) {
        _c[f.key] = TextEditingController(text: '${_v[f.key] ?? ''}');
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [..._c.values, ..._q.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _collect() {
    final d = <String, dynamic>{...?_existing?.data};
    for (final f in spec.fields) {
      d[f.key] = _valueOf(f);
    }
    if (widget.questions.isNotEmpty) d['answers'] = {for (final q in widget.questions) q: _q[q]!.text.trim()};
    return d;
  }

  dynamic _valueOf(Fld f) {
    switch (f.t) {
      case FT.number:
      case FT.money:
        final t = _c[f.key]!.text.trim().replaceAll(',', '');
        if (t.isEmpty) return '';
        final n = num.tryParse(t);
        return n == null ? t : (n == n.roundToDouble() && f.t == FT.number ? n.toInt() : n);
      case FT.choice:
      case FT.ref:
        return _v[f.key] ?? '';
      case FT.multiref:
        return _v[f.key] ?? <String>[];
      case FT.flag:
        return _v[f.key] == true;
      default:
        return _c[f.key]!.text.trim();
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    for (final f in spec.fields) {
      if (f.req && (f.t == FT.choice || f.t == FT.ref) && ('${_v[f.key] ?? ''}').isEmpty) {
        toast(context, 'Please choose: ${f.label}');
        return;
      }
    }
    setState(() => _busy = true);
    try {
      var data = _collect();
      final priv = <String, dynamic>{for (final f in spec.privFields) f.key: _valueOf(f)};
      final bs = widget.beforeSave ?? spec.beforeSave;
      if (bs != null) {
        final r = await bs(data, _existing);
        if (r == null) {
          if (mounted) setState(() => _busy = false);
          return;
        }
        data = r;
      }
      final summary = '${spec.title}: ${spec.titleOf(Rec(id: 'x', orgId: '', type: spec.type, data: data, updatedAt: ''))}';
      final Rec rec = spec.privType != null
          ? await Store.saveWithPrivate(spec, id: widget.id, data: data, priv: priv, summary: summary)
          : await Store.save(spec.type, id: widget.id, data: data, summary: summary);
      widget.afterSave?.call(rec);
      if (mounted) {
        Navigator.pop(context, rec);
        toast(context, '${spec.title} saved');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, 'Could not save: $e');
      }
    }
  }

  Widget _field(Fld f) {
    final locked = widget.locked.contains(f.key);
    final label = f.label + (f.req ? ' *' : '');
    switch (f.t) {
      case FT.text:
      case FT.phone:
      case FT.email:
        return TextFormField(
          controller: _c[f.key], enabled: !locked,
          keyboardType: f.t == FT.phone ? TextInputType.phone : (f.t == FT.email ? TextInputType.emailAddress : TextInputType.text),
          textCapitalization: f.t == FT.text ? TextCapitalization.sentences : TextCapitalization.none,
          decoration: InputDecoration(labelText: label, hintText: f.hint),
          validator: f.req ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null,
        );
      case FT.multiline:
        return TextFormField(
          controller: _c[f.key], enabled: !locked, minLines: 2, maxLines: 6, textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label, hintText: f.hint, alignLabelWithHint: true),
          validator: f.req ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null,
        );
      case FT.number:
      case FT.money:
        return TextFormField(
          controller: _c[f.key], enabled: !locked,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(labelText: label, hintText: f.hint),
          validator: (v) {
            final t = (v ?? '').trim().replaceAll(',', '');
            if (t.isEmpty) return f.req ? 'Required' : null;
            return num.tryParse(t) == null ? 'Enter a number' : null;
          },
        );
      case FT.date:
        return DateField(label: f.label, controller: _c[f.key]!, required: f.req);
      case FT.time:
        return TimeField(label: f.label, controller: _c[f.key]!);
      case FT.choice:
        final opts = optionsFor(spec, f, _v, _ministries);
        final cur = '${_v[f.key] ?? ''}';
        return DropdownButtonFormField<String>(
          value: opts.contains(cur) ? cur : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [for (final o in opts) DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis))],
          onChanged: locked ? null : (v) => setState(() {
            _v[f.key] = v;
            domainOnChange(spec, f.key, _v);
          }),
        );
      case FT.ref:
        final items = _refs[f.ref] ?? {};
        final id = '${_v[f.key] ?? ''}';
        return InkWell(
          onTap: locked ? null : () async {
            final r = await pickOne(context, f.label, items, current: id);
            if (r != null) setState(() {
              _v[f.key] = r;
              domainOnChange(spec, f.key, _v);
            });
          },
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, suffixIcon: id.isEmpty || locked ? const Icon(Icons.arrow_drop_down) : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => _v[f.key] = ''))),
            child: Text(id.isEmpty ? 'Choose' : refName(_refs, f.ref!, id), style: TextStyle(color: id.isEmpty ? Theme.of(context).colorScheme.outline : null)),
          ),
        );
      case FT.multiref:
        final items = _refs[f.ref] ?? {};
        final ids = [for (final x in (_v[f.key] as List? ?? const [])) '$x'];
        return InkWell(
          onTap: locked ? null : () async {
            final r = await pickMany(context, f.label, items, ids.toSet());
            if (r != null) setState(() => _v[f.key] = r.toList());
          },
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.arrow_drop_down)),
            child: ids.isEmpty
                ? Text('Choose', style: TextStyle(color: Theme.of(context).colorScheme.outline))
                : Wrap(spacing: 6, runSpacing: 4, children: [for (final i in ids) Chip(label: Text(refName(_refs, f.ref!, i)), visualDensity: VisualDensity.compact)]),
          ),
        );
      case FT.flag:
        return SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(f.label), value: _v[f.key] == true, onChanged: locked ? null : (x) => setState(() => _v[f.key] = x));
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.id != null;
    return SkyScaffold(
      appBar: AppBar(title: Text(widget.titleOverride ?? '${editing ? 'Edit' : 'New'} ${spec.title.toLowerCase()}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(padding: const EdgeInsets.all(20), children: [
                for (final f in spec.fields) ...[_field(f), const SizedBox(height: 12)],
                if (widget.questions.isNotEmpty) ...[
                  Text('Questions for this ministry', style: serif(17)),
                  const SizedBox(height: 10),
                  for (final q in widget.questions) ...[
                    TextFormField(controller: _q[q], minLines: 1, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: q)),
                    const SizedBox(height: 12),
                  ],
                ],
                if (spec.privFields.isNotEmpty && Perms.canWrite(spec.privType!)) ...[
                  const SizedBox(height: 4),
                  Row(children: [const Icon(Icons.lock_outline, size: 18), const SizedBox(width: 6), Expanded(child: Text('Restricted details (coordinators only)', style: serif(17)))]),
                  const SizedBox(height: 10),
                  for (final f in spec.privFields) ...[_field(f), const SizedBox(height: 12)],
                ],
                const SizedBox(height: 6),
                FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save')),
              ]),
            ),
    );
  }
}

// ====================================================================== list
class EntityListScreen extends StatefulWidget {
  final Spec spec;
  final String? title;
  final bool Function(Rec)? filter;
  final Map<String, dynamic> prefill; // for the + button
  final bool canAdd;
  final Widget Function(Rec)? trailing;
  final void Function(BuildContext, Rec)? onOpen;
  const EntityListScreen({super.key, required this.spec, this.title, this.filter, this.prefill = const {}, this.canAdd = true, this.trailing, this.onOpen});
  @override
  State<EntityListScreen> createState() => _EntityListScreenState();
}

class _EntityListScreenState extends State<EntityListScreen> {
  String _q = '', _status = '';

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final canAdd = widget.canAdd && Perms.canWrite(spec.type);
    return SkyScaffold(
      appBar: AppBar(title: Text(widget.title ?? spec.plural)),
      floatingActionButton: canAdd ? FloatingActionButton.extended(onPressed: () => go(context, EntityEditScreen(spec: spec, prefill: widget.prefill)), icon: const Icon(Icons.add), label: Text('Add ${spec.title.toLowerCase()}')) : null,
      body: Live<List<Rec>>(
        load: () async => [for (final r in await Store.sorted(spec.type)) if (widget.filter == null || widget.filter!(r)) r],
        builder: (c, all) {
          final statuses = spec.statusKey == null ? <String>[] : ({for (final r in all) r.s(spec.statusKey!)}..remove('')).toList()..sort();
          final rows = [
            for (final r in all)
              if ((_status.isEmpty || r.s(spec.statusKey ?? '') == _status) && (_q.isEmpty || '${spec.titleOf(r)} ${spec.subtitleOf(r)} ${r.data.values.join(' ')}'.toLowerCase().contains(_q))) r,
          ];
          return Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6), child: TextField(decoration: searchDecoration('Search ${spec.plural.toLowerCase()}'), onChanged: (v) => setState(() => _q = v.trim().toLowerCase()))),
            if (statuses.length > 1)
              SizedBox(
                height: 46,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                  Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: const Text('All'), selected: _status.isEmpty, onSelected: (_) => setState(() => _status = ''))),
                  for (final s in statuses) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(s), selected: _status == s, onSelected: (_) => setState(() => _status = _status == s ? '' : s))),
                ]),
              ),
            Expanded(
              child: rows.isEmpty
                  ? EmptyState(spec.icon, all.isEmpty ? 'No ${spec.plural.toLowerCase()} yet.${canAdd ? ' Tap + to add one.' : ''}' : 'Nothing matches.')
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: rows.length,
                      itemBuilder: (c, i) => RecordRow(rec: rows[i], spec: spec, trailing: widget.trailing?.call(rows[i]), onTap: () => (widget.onOpen ?? openRecord)(context, rows[i])),
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

class RecordRow extends StatelessWidget {
  final Rec rec;
  final Spec spec;
  final Widget? trailing;
  final VoidCallback onTap;
  const RecordRow({super.key, required this.rec, required this.spec, required this.onTap, this.trailing});
  @override
  Widget build(BuildContext context) => RowCard(
        onTap: onTap,
        tint: alertTint(spec.alert?.call(rec) ?? 0),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(backgroundColor: spec.color.withValues(alpha: 0.15), child: Icon(spec.icon, color: spec.color)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(spec.titleOf(rec), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              const SizedBox(height: 2),
              Text(spec.subtitleOf(rec), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5)),
            ])),
            if (trailing != null) trailing! else if (spec.statusKey != null) StatusChip(rec.s(spec.statusKey!)),
          ]),
        ),
      );
}

// ====================================================================== detail
/// Shows every field of a record (references resolved to names) with edit / delete, and room for type-specific sections.
class EntityDetailScreen extends StatelessWidget {
  final String id;
  final Spec spec;
  final Widget Function(BuildContext, Rec)? extra;
  final List<Widget> Function(BuildContext, Rec)? actions;
  final BeforeSave? beforeSave;
  final bool canDelete;
  const EntityDetailScreen({super.key, required this.id, required this.spec, this.extra, this.actions, this.beforeSave, this.canDelete = true});

  String _show(Fld f, Rec r, Map<String, Map<String, String>> refs) {
    final v = r.data[f.key];
    switch (f.t) {
      case FT.date:
        return v == null || '$v'.isEmpty ? '' : fmtDate('$v');
      case FT.flag:
        return v == true ? 'Yes' : 'No';
      case FT.ref:
        return '$v'.isEmpty || v == null ? '' : refName(refs, f.ref!, v);
      case FT.multiref:
        return (v as List? ?? const []).map((x) => refName(refs, f.ref!, x)).join(', ');
      case FT.money:
        final n = num.tryParse('${v ?? ''}');
        return n == null ? '' : '₹${money(n)}';
      default:
        return '${v ?? ''}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return SkyScaffold(
      appBar: AppBar(title: Text(spec.title)),
      body: Live<(Rec?, Map<String, Map<String, String>>, Rec?)>(
        load: () async => (await Store.get(id), await loadRefs(spec), spec.privType == null ? null : await Store.priv(id)),
        builder: (c, d) {
          final r = d.$1;
          if (r == null) return const EmptyState(Icons.search_off, 'This record is no longer available.');
          final canEdit = Perms.canWrite(spec.type);
          final conflict = r.conflict != null;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
            Row(children: [
              CircleAvatar(radius: 26, backgroundColor: spec.color.withValues(alpha: 0.15), child: Icon(spec.icon, color: spec.color, size: 28)),
              const SizedBox(width: 12),
              Expanded(child: Text(spec.titleOf(r), style: serif(24))),
              if (spec.statusKey != null) StatusChip(r.s(spec.statusKey!)),
            ]),
            if (conflict)
              Container(margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFFFE9D6), borderRadius: BorderRadius.circular(16)), child: const Text('Someone else changed this record at the same time. Open Sync status to choose which version to keep.')),
            const SizedBox(height: 12),
            RowCard(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
              for (final f in spec.fields)
                if (_show(f, r, d.$2).isNotEmpty) _kv(context, f.label, _show(f, r, d.$2)),
              if (d.$3 != null) ...[
                const Divider(),
                Align(alignment: Alignment.centerLeft, child: Row(children: [const Icon(Icons.lock_outline, size: 16), const SizedBox(width: 6), Text('Restricted', style: serif(15))])),
                for (final f in spec.privFields)
                  if (_show(f, d.$3!, d.$2).isNotEmpty) _kv(context, f.label, _show(f, d.$3!, d.$2)),
              ],
              const Divider(),
              _kv(context, 'Last updated', '${fmtDateTime(r.updatedAt)}${r.by.isEmpty ? '' : ' by ${r.by}'}'),
            ]))),
            if (extra != null) extra!(context, r),
            for (final ch in spec.children) _Children(parent: r, def: ch),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.center, children: [
              ...?actions?.call(context, r),
              for (final a in spec.actions)
                if (canEdit && (a.roles == null || Perms.hasAny(a.roles!)) && a.visible(r))
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      if (a.confirm != null && !await confirm(context, a.label, a.confirm!, yes: a.label)) return;
                      final merged = {...r.data, ...a.apply(r)};
final bs = beforeSave ?? spec.beforeSave;
final out = bs == null ? merged : await bs(merged, r);
if (out == null) return;
await Store.save(spec.type, id: r.id, data: out, summary: '${spec.title}: ${a.label} - ${spec.titleOf(r)}');
                    },
                    icon: Icon(a.icon), label: Text(a.label),
                  ),
              if (canEdit) OutlinedButton.icon(onPressed: () => go(context, EntityEditScreen(spec: spec, id: r.id, beforeSave: beforeSave)), icon: const Icon(Icons.edit_outlined), label: const Text('Edit')),
              if (canEdit && canDelete)
                OutlinedButton.icon(
                  onPressed: () async {
                    if (!await confirm(context, 'Delete ${spec.title.toLowerCase()}?', 'This removes it from every device at the next sync.', yes: 'Delete')) return;
                    await Store.remove(r, '${spec.title}: ${spec.titleOf(r)}');
                    if (context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  label: const Text('Delete', style: TextStyle(color: Colors.red)),
                ),
            ]),
          ]);
        },
      ),
    );
  }

  Widget _kv(BuildContext c, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 128, child: Text(k, style: TextStyle(color: Theme.of(c).colorScheme.outline, fontSize: 12.5))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w500))),
        ]),
      );
}

/// Opens the right detail screen for any record (specific screens are registered by the feature files).
final Map<String, Widget Function(Rec)> detailBuilders = {};

void openRecord(BuildContext context, Rec r) {
  final b = detailBuilders[r.type];
  final spec = specs[r.type];
  if (b != null) {
    go(context, b(r));
  } else if (spec != null) {
    go(context, EntityDetailScreen(id: r.id, spec: spec));
  }
}

/// Records of another type that point to a record (replies of a ticket, movements of an item ...), with a button to add one.
class _Children extends StatelessWidget {
  final Rec parent;
  final ChildDef def;
  const _Children({required this.parent, required this.def});
  @override
  Widget build(BuildContext context) {
    final spec = specs[def.type]!;
    if (!Perms.canRead(def.type)) return const SizedBox.shrink();
    final canAdd = Perms.canWrite(def.type);
    return Live<List<Rec>>(
      load: () async => [for (final r in await Store.sorted(def.type)) if (r.s(def.refKey) == parent.id) r],
      builder: (c, rows) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: RowCard(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Padding(padding: const EdgeInsets.only(left: 8), child: Text('${def.label} (${rows.length})', maxLines: 1, overflow: TextOverflow.ellipsis, style: serif(17)))),
                if (canAdd) TextButton.icon(onPressed: () => go(context, EntityEditScreen(spec: spec, prefill: {def.refKey: parent.id})), icon: const Icon(Icons.add, size: 18), label: const Text('Add')),
              ]),
              for (final r in rows.take(30))
                ListTile(
                  dense: true,
                  leading: Icon(spec.icon, color: spec.color, size: 20),
                  title: Text(spec.titleOf(r), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(spec.subtitleOf(r), maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: spec.alert != null && spec.alert!(r) > 0 ? Icon(Icons.circle, size: 14, color: alertColor(spec.alert!(r))) : null,
                  onTap: () => openRecord(context, r),
                ),
              if (rows.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Text('None yet.', style: TextStyle(color: Theme.of(context).colorScheme.outline))),
            ]),
          ),
        ),
      ),
    );
  }
}
