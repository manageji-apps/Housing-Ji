import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'specs.dart';
import 'sync.dart';
import 'util.dart';

export 'specs.dart';

/// Records are always read from / written to the device first. The sync engine copies them to the Google Sheet later.
class Store {
  static Db get _db => Db.instance;
  static AppState get _app => AppState.instance;

  /// Records of a type that this person may see (the sheet only sends these; the check is repeated here for records made on this device).
  static Future<List<Rec>> list(String type) async => [for (final r in await _db.list(_app.orgId, type)) if (Perms.canSee(r)) r];

  static Future<Rec?> get(String id) async {
    final r = await _db.get(id);
    return (r == null || r.deleted) ? null : r;
  }

  static Future<List<Rec>> sorted(String type) async {
    final spec = specs[type];
    final r = await list(type);
    final dk = spec?.dateKey;
    if (dk != null) {
      r.sort((a, b) {
        final c = a.s(dk).compareTo(b.s(dk));
        return c != 0 ? c : a.updatedAt.compareTo(b.updatedAt);
      });
      if (spec!.descending) return r.reversed.toList();
    } else {
      r.sort((a, b) => (spec?.titleOf(a) ?? a.id).toLowerCase().compareTo((spec?.titleOf(b) ?? b.id).toLowerCase()));
    }
    return r;
  }

  /// id -> display name for pickers and for showing what a reference points to.
  static Future<Map<String, String>> names(String type) async {
    final spec = specs[type];
    return {for (final r in await list(type)) r.id: spec?.titleOf(r) ?? r.s('name')};
  }

  // ------------------------------------------------------------------ numbering (ACT-2026-001)
  static String numKey(String type) => 'no';

  static Future<String> nextNo(String type, String prefix) async {
    final year = DateTime.now().year;
    final n = (await _db.list(_app.orgId, type, includeDeleted: true)).where((r) => r.s(numKey(type)).startsWith('$prefix-$year-')).length + 1;
    return '$prefix-$year-${n.toString().padLeft(3, '0')}';
  }

  // ------------------------------------------------------------------ writing
  /// Adds readable copies of what the references point to (activityName, beneficiaryName, ...), so lists, exports and the
  /// spreadsheet stay readable even when the other record is not visible to the reader.
  static Future<Map<String, dynamic>> decorate(String type, Map<String, dynamic> data) async {
    final spec = specs[type];
    final out = {...data};
    if (spec == null) return out;
    for (final f in spec.fields) {
      if (f.t != FT.ref || !f.key.endsWith('Id')) continue;
      final id = '${data[f.key] ?? ''}';
      final base = f.key.substring(0, f.key.length - 2);
      if (id.isEmpty) {
        out.remove('${base}Name');
        continue;
      }
      final t = await _db.get(id);
      if (t == null) continue;
      out['${base}Name'] = specs[f.ref]?.titleOf(t) ?? t.s('name');
    }
    return out;
  }

  /// Creates (id == null) or edits a record. Saved on the device first and marked for upload to the sheet.
  static Future<Rec> save(String type, {String? id, required Map<String, dynamic> data, String? summary, bool audit = true, bool decorate = true}) async {
    final me = _app.mobile;
    final existing = id == null ? null : await _db.get(id);
    final spec = specs[type];
    var d = decorate ? await Store.decorate(type, data) : {...data};
    if (spec?.numberPrefix != null && d[numKey(type)] == null && (existing == null || existing.s(numKey(type)).isEmpty)) {
      d[numKey(type)] = await nextNo(type, spec!.numberPrefix!);
    } else if (existing != null && existing.s(numKey(type)).isNotEmpty && d[numKey(type)] == null) {
      d[numKey(type)] = existing.s(numKey(type));
    }
    final Rec rec;
    if (existing != null) {
      existing.edit(by: me, newData: d, isDeleted: existing.deleted ? false : null);
      rec = existing;
    } else {
      rec = Rec(id: id ?? newId(), orgId: _app.orgId, type: type, data: d, updatedAt: nowIso(), by: me);
    }
    rec.dirty = !_app.isLocal;
    await _db.put(rec);
    if (audit && summary != null) await _audit(existing == null ? 'created' : 'edited', type, rec.id, summary);
    if (spec?.afterSave != null) await spec!.afterSave!(rec);
    SyncEngine.instance.trigger();
    return rec;
  }

  /// A person with a private companion record (member -> member_private, beneficiary -> beneficiary_private).
  static String privId(String id) => 'p-$id';

  static Future<Rec?> priv(String id) => get(privId(id));

  static Future<Rec> saveWithPrivate(Spec spec, {String? id, required Map<String, dynamic> data, required Map<String, dynamic> priv, required String summary}) async {
    final rec = await save(spec.type, id: id, data: data, summary: summary);
    if (spec.privType != null && Perms.canWrite(spec.privType!) && priv.values.any((v) => '$v'.isNotEmpty)) {
      await save(spec.privType!, id: privId(rec.id), data: {...priv, 'ownerId': rec.id, 'unitId': data['unitId'] ?? ''}, audit: false, decorate: false);
    }
    return rec;
  }

  static Future<void> remove(Rec r, String summary) async {
    r.edit(by: _app.mobile, isDeleted: true);
    r.dirty = !_app.isLocal;
    await _db.put(r);
    await _audit('deleted', r.type, r.id, summary);
    SyncEngine.instance.trigger();
  }

  static Future<void> _audit(String action, String type, String targetId, String summary) async {
    final rec = Rec(
      id: newId(), orgId: _app.orgId, type: tAudit, updatedAt: nowIso(), by: _app.mobile,
      data: {'action': action, 'entity': type, 'targetId': targetId, 'summary': summary, 'by': _app.mobile, 'at': nowIso()},
    )..dirty = !_app.isLocal;
    await _db.put(rec);
  }

  static Future<void> audit(String action, String type, String targetId, String summary) => _audit(action, type, targetId, summary);

  static Future<List<Rec>> audits() async {
    final r = await _db.list(_app.orgId, tAudit);
    r.sort((a, b) => b.s('at').compareTo(a.s('at')));
    return r;
  }

  // ------------------------------------------------------------------ organisation settings (admin)
  static Future<void> saveSettings({String? name, String? logo, bool clearLogo = false}) async {
    final cur = <String, dynamic>{'name': name ?? _app.orgName, 'logo': clearLogo ? null : (logo ?? _app.logo)};
    await _app.applySettings(cur);
    await save(tSettings, id: 'settings-${_app.orgId}', data: cur, summary: 'Organisation settings changed', decorate: false);
  }

}
